// Reads FBX files and deforms their meshes. Everything that Haxe sees is in "character space":
// meters, Y is up, and every vertex is already placed like it is on the file's rest pose.
#include "ufbx.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <map>
#include <string>
#include <unordered_map>
#include <vector>

struct Vec3 { float x, y, z; };
struct Influence { int bone[4]; float weight[4]; };
struct MorphOffset { int vertex; Vec3 pos, nrm; };

struct Chunk
{
	std::string mesh, material;
	int texture = -1;
	float color[4] = {1, 1, 1, 1};
	std::vector<Vec3> pos, nrm;
	std::vector<float> uv;
	std::vector<Influence> influences;
	std::vector<unsigned short> indices;
	std::map<int, std::vector<MorphOffset>> morphs;
};

struct Clip
{
	std::string name;
	double begin = 0, length = 0;
	int frames = 0;
	std::vector<float> nodes; // frames * nodes * 7: rotation from the rest pose, then position
	std::vector<int> morphIds;
	std::vector<float> morphs; // frames * morphIds
};

struct Model
{
	std::vector<std::string> nodeNames, morphNames, textureNames;
	std::vector<int> nodeParents;
	std::vector<Vec3> nodePos;
	std::vector<char> nodeIsBone;
	std::vector<float> morphDefaults;
	std::vector<std::string> textureData;
	std::vector<Chunk> chunks;
	std::vector<Clip> clips;
};

static std::vector<Model *> models;
static std::string lastError;

static Vec3 toVec(ufbx_vec3 v) { return {(float)v.x, (float)v.y, (float)v.z}; }

static Vec3 normalized(ufbx_vec3 v)
{
	double len = std::sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
	if (len < 1e-12) return {0, 1, 0};
	return {(float)(v.x / len), (float)(v.y / len), (float)(v.z / len)};
}

struct CornerKey
{
	uint32_t vertex, normal, uv;
	bool operator==(const CornerKey &o) const { return vertex == o.vertex && normal == o.normal && uv == o.uv; }
};
struct CornerHash
{
	size_t operator()(const CornerKey &k) const { return (k.vertex * 73856093u) ^ (k.normal * 19349663u) ^ (k.uv * 83492791u); }
};

static int addTexture(Model &m, std::map<ufbx_texture *, int> &known, ufbx_texture *tex)
{
	if (!tex) return -1;
	if (tex->type != UFBX_TEXTURE_FILE && tex->file_textures.count > 0) tex = tex->file_textures.data[0];
	auto it = known.find(tex);
	if (it != known.end()) return it->second;

	std::string name = tex->relative_filename.length ? tex->relative_filename.data : tex->filename.data;
	size_t slash = name.find_last_of("/\\");
	if (slash != std::string::npos) name = name.substr(slash + 1);
	if (name.empty()) name = tex->name.data;

	int id = (int)m.textureNames.size();
	m.textureNames.push_back(name);
	m.textureData.push_back(std::string((const char *)tex->content.data, tex->content.size));
	known[tex] = id;
	return id;
}

/** Vertices without weights would stay in place while everything else moves, so they follow the ones next to them **/
static void attachLoose(ufbx_mesh *mesh, ufbx_skin_deformer *skin, std::vector<Influence> &influences)
{
	std::vector<char> loose(mesh->num_vertices, 0);
	size_t left = 0;
	for (size_t v = 0; v < mesh->num_vertices; v++)
	{
		bool attached = false;
		if (v < skin->vertices.count)
		{
			ufbx_skin_vertex sv = skin->vertices.data[v];
			for (uint32_t w = 0; w < sv.num_weights && !attached; w++)
			{
				ufbx_skin_weight weight = skin->weights.data[sv.weight_begin + w];
				attached = weight.weight > 0 && skin->clusters.data[weight.cluster_index]->bone_node;
			}
		}
		if (!attached) { loose[v] = 1; left++; }
	}
if (left == mesh->num_vertices) return;
	for (bool changed = true; changed && left > 0;)
	{
		changed = false;
		for (size_t f = 0; f < mesh->faces.count; f++)
		{
			ufbx_face face = mesh->faces.data[f];
			int from = -1;
			bool any = false;
			for (uint32_t i = 0; i < face.num_indices; i++)
			{
				uint32_t v = mesh->vertex_indices.data[face.index_begin + i];
				if (loose[v]) any = true;
				else if (from < 0) from = (int)v;
			}
			if (!any || from < 0) continue;
			for (uint32_t i = 0; i < face.num_indices; i++)
			{
				uint32_t v = mesh->vertex_indices.data[face.index_begin + i];
				if (!loose[v]) continue;
				influences[v] = influences[from];
				loose[v] = 0;
				left--;
				changed = true;
			}
		}
	}
}

static void readMesh(Model &m, ufbx_mesh *mesh, ufbx_node *node, std::map<ufbx_texture *, int> &textures, std::map<std::string, int> &morphIds)
{
	ufbx_skin_deformer *skin = mesh->skin_deformers.count ? mesh->skin_deformers.data[0] : nullptr;

	// Where every vertex ends up on the rest pose, and what moves it
	std::vector<ufbx_matrix> toWorld(mesh->num_vertices), toWorldNormal(mesh->num_vertices);
	std::vector<Influence> influences(mesh->num_vertices);
	for (size_t v = 0; v < mesh->num_vertices; v++)
	{
		Influence inf = {{(int)node->typed_id, 0, 0, 0}, {1, 0, 0, 0}};
		inf.bone[0] = (int)node->element_id;
		toWorld[v] = node->geometry_to_world;
		if (skin && v < skin->vertices.count && skin->vertices.data[v].num_weights > 0)
		{
			toWorld[v] = ufbx_get_skin_vertex_matrix(skin, v, &node->geometry_to_world);
			ufbx_skin_vertex sv = skin->vertices.data[v]; // Sorted from the strongest to the weakest
			float total = 0;
			int count = 0;
			for (uint32_t w = 0; w < sv.num_weights && count < 4; w++)
			{
				ufbx_skin_weight weight = skin->weights.data[sv.weight_begin + w];
				ufbx_node *bone = skin->clusters.data[weight.cluster_index]->bone_node;
				if (!bone || weight.weight <= 0) continue;
				inf.bone[count] = (int)bone->element_id;
				inf.weight[count++] = (float)weight.weight;
				total += (float)weight.weight;
			}
			if (total > 0) for (int i = 0; i < 4; i++) inf.weight[i] = i < count ? inf.weight[i] / total : 0;
			else inf.weight[0] = 1;
		}
		for (int i = 0; i < 4; i++) if (inf.weight[i] <= 0) inf.bone[i] = inf.bone[0];
		influences[v] = inf;
		toWorldNormal[v] = ufbx_matrix_for_normals(&toWorld[v]);
	}
	if (skin) attachLoose(mesh, skin, influences);

	std::vector<uint32_t> tris(mesh->max_face_triangles * 3);
	size_t firstChunk = m.chunks.size();
	std::vector<std::vector<int>> copies(mesh->num_vertices); // chunk and index pairs of every vertex

	for (size_t p = 0; p < mesh->material_parts.count; p++)
	{
		ufbx_mesh_part &part = mesh->material_parts.data[p];
		if (part.num_triangles == 0) continue;

		Chunk base;
		base.mesh = node->name.data;
		ufbx_material *mat = p < node->materials.count ? node->materials.data[p] : (p < mesh->materials.count ? mesh->materials.data[p] : nullptr);
		if (mat)
		{
			base.material = mat->name.data;
			ufbx_texture *tex = mat->pbr.base_color.texture ? mat->pbr.base_color.texture : mat->fbx.diffuse_color.texture;
			base.texture = addTexture(m, textures, tex);
			if (base.texture < 0)
			{
				ufbx_vec4 c = mat->pbr.base_color.has_value ? mat->pbr.base_color.value_vec4 : mat->fbx.diffuse_color.value_vec4;
				// FBX colors are linear
				base.color[0] = (float)std::pow(std::max(0.0, (double)c.x), 1 / 2.2);
				base.color[1] = (float)std::pow(std::max(0.0, (double)c.y), 1 / 2.2);
				base.color[2] = (float)std::pow(std::max(0.0, (double)c.z), 1 / 2.2);
			}
		}

		std::unordered_map<CornerKey, int, CornerHash> seen;
		m.chunks.push_back(base);
		for (size_t f = 0; f < part.num_faces; f++)
		{
			ufbx_face face = mesh->faces.data[part.face_indices.data[f]];
			uint32_t numTris = ufbx_triangulate_face(tris.data(), tris.size(), mesh, face);

			// The GPU buffers use 16 bit indices
			if (m.chunks.back().pos.size() + numTris * 3 > 65000)
			{
				m.chunks.push_back(base);
				seen.clear();
			}
			int chunkId = (int)m.chunks.size() - 1;
			Chunk &c = m.chunks.back();

			for (uint32_t i = 0; i < numTris * 3; i++)
			{
				uint32_t corner = tris[i];
				uint32_t v = mesh->vertex_indices.data[corner];
				CornerKey key = {v, mesh->vertex_normal.exists ? mesh->vertex_normal.indices.data[corner] : 0,
					mesh->vertex_uv.exists ? mesh->vertex_uv.indices.data[corner] : 0};
				auto it = seen.find(key);
				int index;
				if (it != seen.end()) index = it->second;
				else
				{
					index = (int)c.pos.size();
					seen[key] = index;
					c.pos.push_back(toVec(ufbx_transform_position(&toWorld[v], mesh->vertices.data[v])));
					ufbx_vec3 n = {0, 1, 0};
					if (mesh->vertex_normal.exists) n = ufbx_get_vertex_vec3(&mesh->vertex_normal, corner);
					c.nrm.push_back(normalized(ufbx_transform_direction(&toWorldNormal[v], n)));
					ufbx_vec2 uv = {0, 0};
					if (mesh->vertex_uv.exists) uv = ufbx_get_vertex_vec2(&mesh->vertex_uv, corner);
					c.uv.push_back((float)uv.x);
					c.uv.push_back((float)(1 - uv.y));
					c.influences.push_back(influences[v]);
					copies[v].push_back(chunkId);
					copies[v].push_back(index);
				}
				c.indices.push_back((unsigned short)index);
			}
		}
	}
	if (m.chunks.size() == firstChunk) return;

	for (size_t d = 0; d < mesh->blend_deformers.count; d++)
	{
		ufbx_blend_deformer *blend = mesh->blend_deformers.data[d];
		for (size_t k = 0; k < blend->channels.count; k++)
		{
			ufbx_blend_channel *channel = blend->channels.data[k];
			ufbx_blend_shape *shape = channel->target_shape;
			if (!shape) continue;

			std::string name = channel->name.data;
			// Some programs export these as "Mesh.Shape"
			if (!morphIds.count(name))
			{
				morphIds[name] = (int)m.morphNames.size();
				m.morphNames.push_back(name);
				m.morphDefaults.push_back((float)channel->weight);
			}
			int id = morphIds[name];

			for (size_t o = 0; o < shape->num_offsets; o++)
			{
				uint32_t v = shape->offset_vertices.data[o];
				if (v >= mesh->num_vertices) continue;
				Vec3 pos = toVec(ufbx_transform_direction(&toWorld[v], shape->position_offsets.data[o]));
				Vec3 nrm = {0, 0, 0};
				if (o < shape->normal_offsets.count) nrm = toVec(shape->normal_offsets.data[o]);
				if (std::fabs(pos.x) + std::fabs(pos.y) + std::fabs(pos.z) < 1e-7f) continue;
				for (size_t c = 0; c + 1 < copies[v].size(); c += 2)
					m.chunks[copies[v][c]].morphs[id].push_back({copies[v][c + 1], pos, nrm});
			}
		}
	}
}

static bool isRestPose(ufbx_anim_stack *stack)
{
	std::string name = stack->name.data, text;
	for (char c : name.substr(name.rfind('|') + 1))
		if (std::isalpha((unsigned char)c)) text += (char)std::tolower((unsigned char)c);
	return text == "tpose" || text == "apose" || text == "restpose" || text == "bindpose";
}

/**
 * Where every node is when the character isn't doing anything. Files that only have animations usually get saved in the middle
 * of one, so an animation called "T-Pose" or the bind pose are used if they exist.
 */
static std::vector<ufbx_matrix> restPose(ufbx_scene *scene, const std::vector<int> &nodeIds, bool onlyAnimations)
{
	std::vector<ufbx_matrix> rest;
	ufbx_anim_stack *stack = nullptr;
	if (onlyAnimations)
		for (size_t i = 0; i < scene->anim_stacks.count; i++)
			if (isRestPose(scene->anim_stacks.data[i])) stack = scene->anim_stacks.data[i];

	for (size_t n = 0; n < scene->nodes.count; n++)
	{
		ufbx_node *node = scene->nodes.data[n];
		if (!onlyAnimations || !node->parent)
		{
			rest.push_back(node->node_to_world);
			continue;
		}

		bool found = false;
		if (!stack && node->bind_pose)
			for (size_t i = 0; i < node->bind_pose->bone_poses.count && !found; i++)
				if (node->bind_pose->bone_poses.data[i].bone_node == node)
				{
					rest.push_back(node->bind_pose->bone_poses.data[i].bone_to_world);
					found = true;
				}
		if (found) continue;

		ufbx_transform local = stack ? ufbx_evaluate_transform(stack->anim, node, stack->time_begin) : node->local_transform;
		ufbx_matrix mat = ufbx_transform_to_matrix(&local);
		rest.push_back(ufbx_matrix_mul(&rest[nodeIds[node->parent->element_id]], &mat));
	}
	return rest;
}

static void readClip(Model &m, ufbx_scene *scene, ufbx_anim_stack *stack, const std::vector<int> &nodeIds, std::map<std::string, int> &morphIds,
	const std::vector<ufbx_matrix> &restMatrices)
{
	Clip clip;
	clip.name = stack->name.data;
	clip.begin = stack->time_begin;
	clip.length = stack->time_end - stack->time_begin;
	if (clip.length <= 0) return;
	clip.frames = std::min(30 * 600, std::max(2, (int)std::ceil(clip.length * 30) + 1));

	size_t count = scene->nodes.count;
	std::vector<ufbx_matrix> rest(count), world(count);
	for (size_t n = 0; n < count; n++) rest[n] = ufbx_matrix_invert(&restMatrices[n]);

	std::vector<ufbx_blend_channel *> channels;
	for (size_t i = 0; i < scene->blend_channels.count; i++)
	{
		ufbx_blend_channel *channel = scene->blend_channels.data[i];
		auto it = morphIds.find(channel->name.data);
		if (it == morphIds.end()) continue;
		bool moves = false;
		for (int f = 0; f < clip.frames && !moves; f++)
		{
			double time = clip.begin + clip.length * f / (clip.frames - 1);
			moves = std::fabs(ufbx_evaluate_blend_weight(stack->anim, channel, time) - channel->weight) > 0.001;
		}
		if (!moves) continue;
		channels.push_back(channel);
		clip.morphIds.push_back(it->second);
	}

	clip.nodes.reserve((size_t)clip.frames * count * 7);
	for (int f = 0; f < clip.frames; f++)
	{
		double time = clip.begin + clip.length * f / (clip.frames - 1);
		for (size_t n = 0; n < count; n++) // Parents always come first
		{
			ufbx_node *node = scene->nodes.data[n];
			ufbx_transform local = node->is_root ? node->local_transform : ufbx_evaluate_transform(stack->anim, node, time);
			ufbx_matrix mat = ufbx_transform_to_matrix(&local);
			world[n] = node->parent ? ufbx_matrix_mul(&world[nodeIds[node->parent->element_id]], &mat) : mat;

			ufbx_matrix delta = ufbx_matrix_mul(&world[n], &rest[n]);
			for (int c = 0; c < 3; c++)
			{
				Vec3 col = normalized(delta.cols[c]);
				delta.cols[c] = {col.x, col.y, col.z};
			}
			delta.cols[3] = {0, 0, 0};
			ufbx_transform t = ufbx_matrix_to_transform(&delta);
			float out[7] = {(float)t.rotation.x, (float)t.rotation.y, (float)t.rotation.z, (float)t.rotation.w,
				(float)world[n].cols[3].x, (float)world[n].cols[3].y, (float)world[n].cols[3].z};
			clip.nodes.insert(clip.nodes.end(), out, out + 7);
		}
		for (ufbx_blend_channel *channel : channels) clip.morphs.push_back((float)ufbx_evaluate_blend_weight(stack->anim, channel, time));
	}
	m.clips.push_back(std::move(clip));
}

static Model *get(int id) { return id >= 0 && id < (int)models.size() ? models[id] : nullptr; }

extern "C"
{

const char *m3d_error() { return lastError.c_str(); }

/** Returns -1 if it fails **/
int m3d_load(const char *path, bool onlyAnimations)
{
	ufbx_load_opts opts = {};
	opts.target_axes = ufbx_axes_right_handed_y_up;
	opts.target_unit_meters = 1;
	opts.generate_missing_normals = true;
	opts.ignore_geometry = onlyAnimations;
	opts.ignore_embedded = onlyAnimations;
	opts.ignore_missing_external_files = true;

	ufbx_error error;
	ufbx_scene *scene = ufbx_load_file(path, &opts, &error);
	if (!scene)
	{
		char text[1024];
		ufbx_format_error(text, sizeof(text), &error);
		lastError = text;
		return -1;
	}

	Model *m = new Model();
	std::vector<int> nodeIds(scene->elements.count, 0);
	for (size_t n = 0; n < scene->nodes.count; n++)
	{
		ufbx_node *node = scene->nodes.data[n];
		nodeIds[node->element_id] = (int)n;
		m->nodeNames.push_back(node->name.data);
		m->nodeParents.push_back(node->parent ? nodeIds[node->parent->element_id] : -1);
		m->nodeIsBone.push_back(node->bone != nullptr);
	}

	std::vector<ufbx_matrix> rest = restPose(scene, nodeIds, onlyAnimations);
	for (ufbx_matrix &mat : rest) m->nodePos.push_back(toVec(mat.cols[3]));

	std::map<ufbx_texture *, int> textures;
	std::map<std::string, int> morphIds;
	if (!onlyAnimations)
		for (size_t n = 0; n < scene->nodes.count; n++)
			if (scene->nodes.data[n]->mesh && scene->nodes.data[n]->visible)
				readMesh(*m, scene->nodes.data[n]->mesh, scene->nodes.data[n], textures, morphIds);

	for (Chunk &c : m->chunks)
		for (Influence &inf : c.influences)
			for (int i = 0; i < 4; i++) inf.bone[i] = nodeIds[inf.bone[i]];

	for (size_t i = 0; i < scene->anim_stacks.count; i++)
		if (!onlyAnimations || !isRestPose(scene->anim_stacks.data[i]))
			readClip(*m, scene, scene->anim_stacks.data[i], nodeIds, morphIds, rest);
	ufbx_free_scene(scene);

	for (size_t i = 0; i < models.size(); i++)
		if (!models[i]) { models[i] = m; return (int)i; }
	models.push_back(m);
	return (int)models.size() - 1;
}

void m3d_free(int id)
{
	if (!get(id)) return;
	delete models[id];
	models[id] = nullptr;
}

void m3d_free_textures(int id)
{
	if (get(id)) std::vector<std::string>().swap(get(id)->textureData);
}

/** what: 0 nodes, 1 morphs, 2 textures, 3 chunks, 4 clips **/
int m3d_count(int id, int what)
{
	Model *m = get(id);
	if (!m) return 0;
	switch (what)
	{
		case 0: return (int)m->nodeNames.size();
		case 1: return (int)m->morphNames.size();
		case 2: return (int)m->textureNames.size();
		case 3: return (int)m->chunks.size();
		default: return (int)m->clips.size();
	}
}

/** what: 0 node, 1 morph, 2 texture, 3 mesh of a chunk, 4 clip, 5 material of a chunk **/
const char *m3d_name(int id, int what, int i)
{
	Model *m = get(id);
	switch (what)
	{
		case 0: return m->nodeNames[i].c_str();
		case 1: return m->morphNames[i].c_str();
		case 2: return m->textureNames[i].c_str();
		case 3: return m->chunks[i].mesh.c_str();
		case 4: return m->clips[i].name.c_str();
		default: return m->chunks[i].material.c_str();
	}
}

int m3d_node_parent(int id, int node) { return get(id)->nodeParents[node]; }
bool m3d_node_is_bone(int id, int node) { return get(id)->nodeIsBone[node] != 0; }
float m3d_node_pos(int id, int node, int axis) { return (&get(id)->nodePos[node].x)[axis]; }
float m3d_morph_default(int id, int morph) { return get(id)->morphDefaults[morph]; }

int m3d_texture_size(int id, int texture) { return texture < (int)get(id)->textureData.size() ? (int)get(id)->textureData[texture].size() : 0; }
void m3d_texture_data(int id, int texture, unsigned char *out) { memcpy(out, get(id)->textureData[texture].data(), get(id)->textureData[texture].size()); }

int m3d_chunk_vertices(int id, int chunk) { return (int)get(id)->chunks[chunk].pos.size(); }
int m3d_chunk_indices(int id, int chunk) { return (int)get(id)->chunks[chunk].indices.size(); }
void m3d_chunk_index_data(int id, int chunk, unsigned char *out) { memcpy(out, get(id)->chunks[chunk].indices.data(), get(id)->chunks[chunk].indices.size() * 2); }

/** Adds [x, y, z, weight] of the vertices that a morph moves, using the result of m3d_skin **/
void m3d_morph_center(int id, int chunk, int morph, const unsigned char *vertsIn, unsigned char *sumOut)
{
	Chunk &c = get(id)->chunks[chunk];
	auto found = c.morphs.find(morph);
	if (found == c.morphs.end()) return;
	const float *verts = (const float *)vertsIn;
	float *sum = (float *)sumOut;
	for (const MorphOffset &o : found->second)
	{
		float weight = std::sqrt(o.pos.x * o.pos.x + o.pos.y * o.pos.y + o.pos.z * o.pos.z);
		for (int i = 0; i < 3; i++) sum[i] += verts[o.vertex * 8 + i] * weight;
		sum[3] += weight;
	}
}

/** Only the triangles that mostly follow the nodes of the mask, returns how many indices there are **/
int m3d_chunk_filter(int id, int chunk, const unsigned char *mask, unsigned char *out)
{
	Chunk &c = get(id)->chunks[chunk];
	std::vector<bool> inside(c.pos.size());
	for (size_t v = 0; v < inside.size(); v++)
	{
		float weight = 0;
		for (int i = 0; i < 4; i++) if (mask[c.influences[v].bone[i]]) weight += c.influences[v].weight[i];
		inside[v] = weight >= 0.5f;
	}
	unsigned short *result = (unsigned short *)out;
	int count = 0;
	for (size_t i = 0; i + 2 < c.indices.size(); i += 3)
	{
		if (!inside[c.indices[i]] || !inside[c.indices[i + 1]] || !inside[c.indices[i + 2]]) continue;
		for (int j = 0; j < 3; j++) result[count++] = c.indices[i + j];
	}
	return count;
}

int m3d_chunk_texture(int id, int chunk) { return get(id)->chunks[chunk].texture; }
float m3d_chunk_color(int id, int chunk, int channel) { return get(id)->chunks[chunk].color[channel]; }

/** Bounding box on the rest pose, side: 0 smallest, 1 biggest **/
float m3d_chunk_bounds(int id, int chunk, int axis, int side)
{
	float best = side ? -1e30f : 1e30f;
	for (Vec3 &p : get(id)->chunks[chunk].pos)
	{
		float v = (&p.x)[axis];
		best = side ? std::max(best, v) : std::min(best, v);
	}
	return best;
}

double m3d_clip_length(int id, int clip) { return get(id)->clips[clip].length; }
int m3d_clip_morphs(int id, int clip) { return (int)get(id)->clips[clip].morphIds.size(); }
int m3d_clip_morph_id(int id, int clip, int i) { return get(id)->clips[clip].morphIds[i]; }

/** nodes: 7 floats each, morphs: one float each. Both can be null. **/
void m3d_clip_sample(int id, int clip, double time, unsigned char *nodesOut, unsigned char *morphsOut)
{
	Model *m = get(id);
	Clip &c = m->clips[clip];
	double pos = std::min(1.0, std::max(0.0, time / c.length)) * (c.frames - 1);
	int a = (int)pos, b = std::min(a + 1, c.frames - 1);
	float t = (float)(pos - a);

	if (nodesOut)
	{
		float *out = (float *)nodesOut;
		size_t count = m->nodeNames.size();
		const float *fa = &c.nodes[a * count * 7], *fb = &c.nodes[b * count * 7];
		for (size_t n = 0; n < count; n++, fa += 7, fb += 7, out += 7)
		{
			float dot = fa[0] * fb[0] + fa[1] * fb[1] + fa[2] * fb[2] + fa[3] * fb[3];
			float s = dot < 0 ? -t : t, len = 0;
			for (int i = 0; i < 4; i++) { out[i] = fa[i] * (1 - t) + fb[i] * s; len += out[i] * out[i]; }
			len = std::sqrt(len);
			for (int i = 0; i < 4; i++) out[i] /= len;
			for (int i = 4; i < 7; i++) out[i] = fa[i] * (1 - t) + fb[i] * t;
		}
	}
	if (morphsOut)
	{
		size_t count = c.morphIds.size();
		for (size_t i = 0; i < count; i++) ((float *)morphsOut)[i] = c.morphs[a * count + i] * (1 - t) + c.morphs[b * count + i] * t;
	}
}

/**
 * nodes: 7 floats each (rotation from the rest pose, current position), morphs: one float each.
 * Writes position, normal and UV of each vertex.
 */
void m3d_skin(int id, int chunk, const unsigned char *nodesIn, const unsigned char *morphsIn, unsigned char *vertsOut)
{
	Model *m = get(id);
	Chunk &c = m->chunks[chunk];
	const float *morphs = (const float *)morphsIn;
	float *out = (float *)vertsOut;

	static std::vector<float> mats;
	size_t nodes = m->nodeNames.size();
	mats.resize(nodes * 12);
	const float *q = (const float *)nodesIn;
	for (size_t n = 0; n < nodes; n++, q += 7)
	{
		float x = q[0], y = q[1], z = q[2], w = q[3], *r = &mats[n * 12];
		r[0] = 1 - 2 * (y * y + z * z); r[1] = 2 * (x * y - z * w);     r[2] = 2 * (x * z + y * w);
		r[4] = 2 * (x * y + z * w);     r[5] = 1 - 2 * (x * x + z * z); r[6] = 2 * (y * z - x * w);
		r[8] = 2 * (x * z - y * w);     r[9] = 2 * (y * z + x * w);     r[10] = 1 - 2 * (x * x + y * y);
		Vec3 p = m->nodePos[n];
		for (int i = 0; i < 3; i++) r[i * 4 + 3] = q[4 + i] - (r[i * 4] * p.x + r[i * 4 + 1] * p.y + r[i * 4 + 2] * p.z);
	}

	static std::vector<Vec3> pos, nrm;
	const Vec3 *srcPos = c.pos.data(), *srcNrm = c.nrm.data();
	bool copied = false;
	for (auto &morph : c.morphs)
	{
		float weight = morphs[morph.first];
		if (std::fabs(weight) < 0.001f) continue;
		if (!copied)
		{
			pos = c.pos;
			nrm = c.nrm;
			srcPos = pos.data();
			srcNrm = nrm.data();
			copied = true;
		}
		for (const MorphOffset &o : morph.second)
		{
			Vec3 &p = pos[o.vertex], &n = nrm[o.vertex];
			p.x += o.pos.x * weight; p.y += o.pos.y * weight; p.z += o.pos.z * weight;
			n.x += o.nrm.x * weight; n.y += o.nrm.y * weight; n.z += o.nrm.z * weight;
		}
	}

	size_t count = c.pos.size();
	for (size_t v = 0; v < count; v++, out += 8)
	{
		const Influence &inf = c.influences[v];
		float r[12];
		const float *first = &mats[inf.bone[0] * 12];
		for (int i = 0; i < 12; i++) r[i] = first[i] * inf.weight[0];
		for (int b = 1; b < 4 && inf.weight[b] > 0; b++)
		{
			const float *mat = &mats[inf.bone[b] * 12];
			for (int i = 0; i < 12; i++) r[i] += mat[i] * inf.weight[b];
		}
		Vec3 p = srcPos[v], n = srcNrm[v];
		for (int i = 0; i < 3; i++)
		{
			out[i] = r[i * 4] * p.x + r[i * 4 + 1] * p.y + r[i * 4 + 2] * p.z + r[i * 4 + 3];
			out[3 + i] = r[i * 4] * n.x + r[i * 4 + 1] * n.y + r[i * 4 + 2] * n.z;
		}
		out[6] = c.uv[v * 2];
		out[7] = c.uv[v * 2 + 1];
	}
}

}
