<!-- Thanks soushimiya for this README template! -->
<a id="readme-top"></a>

<!-- PROJECT LOGO -->
<div align="center">
  <img src="art/readme/fight.jpg" alt="Two 3D characters fighting on the Blazin' stage" width="720">

<h1 align="center">Nover Engine</h1>

  <p align="center">
    A Friday Night Funkin' engine with real 3D characters and stages, based on P-Slice
    <br />
    <br />
    <a href="#features">Features</a>
    ·
    <a href="#build">Building</a>
    ·
    <a href="https://github.com/Psych-Slice/P-Slice/issues">Report Bug or Request Feature</a>
  </p>
</div>

#### Made With
<img src="https://img.shields.io/badge/-HAXE-262626.svg?logo=haxe&style=for-the-badge">


<!-- ABOUT THE PROJECT -->
## About

Nover Engine is a fork of [P-Slice](https://github.com/Psych-Slice/P-Slice), a crossover between Psych Engine and the newest version of Friday Night Funkin' (V-Slice).

It keeps everything from P-Slice, and adds true 3D models, note colors and textures for each character, and more events and editors to use them.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<a id="features"></a>
## Features

### True 3D models, not renders
Characters and stages can be FBX models that the game draws live, on every frame. There are no spritesheets or pre-rendered videos involved.

| Two models as one opponent, taking turns | A 3D stage with a camera that turns |
|-|-|
|![Two 3D characters singing together on the mall stage](art/readme/duo.jpg)|![The Week 1 stage in 3D](art/readme/stage.jpg)|

* **Drop in a model and it sings.** Bones and blendshapes are found by their names, and any humanoid can use the animations that come with the engine: idle, singing, misses, game over, sitting on a speaker, and more. Animations from the FBX work too.
* **Physics** for tails, hair, ears, wings, ribbons and clothes. Characters push them when they touch each other, and stages can have wind.
* **3D stages** with events that turn and swing the camera with the music. 2D characters turn along with them.
* **Fight Mode**: any 3D character can fight like on Blazin', with moves and reactions for each note. It's an event, so it works on any song.
* **They fit in**: pixel stages turn them into pixel art, and dark stages leave only their eyes glowing.
* 2D and 3D characters can be on the same song.

### 3D Character Editor
Pose bones by dragging them, change expressions with a graph of every blendshape over the entire animation, and place keys on a timeline. The changes are saved on the JSON of the character, so the FBX never gets touched.

![The 3D Character Editor](art/readme/editor.jpg)

### Notes for each character
* **Note colors**: every character can have their own, with other ones for alt notes. The ones from the base game already have theirs, and Boyfriend uses the ones that you pick.
* **Note textures**: notes, strums and splashes can use another image for each character, with or without the RGB shader.
* Both are on the "Note Colors" tab of the Character Editor, with a live preview, hex codes, and copy and paste.
* If you'd rather see your own colors, they can be turned off, or used only for the opponent.

![Notes with the colors of each character](art/readme/notes.jpg)

### And also
* Songs of a week start one after the other, without a loading screen in between.
* Custom health bars, more transitions, and events for effects like CRT and glitch shaders.
* Dropdowns with a search bar on every editor.
* A dark title bar on Windows. Scripts can change the title, colors and transparency of the window with `WindowUtils`.

### From P-Slice
| V-Slice's freeplay menu | Results screen|
|-|-|
|![](https://github.com/Psych-Slice/misc/blob/main/showcase/freeplay.png?raw=true) | ![](https://github.com/Psych-Slice/misc/blob/main/showcase/result.png?raw=true)|
|Character selector|Pausable cutscenes|
|![](https://github.com/Psych-Slice/misc/blob/main/showcase/character.png?raw=true)|![](https://github.com/Psych-Slice/misc/blob/main/showcase/pause.png?raw=true)|
|Pico|Player editor|
|![](https://github.com/Psych-Slice/misc/blob/main/showcase/pico.png?raw=true)|![](https://github.com/Psych-Slice/misc/blob/main/showcase/playerEditor.png?raw=true)|

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Using 3D models
Models go on the `models` folder of a mod, and their characters are normal character files with `"model3D"` instead of `"image"`:
```json
"model3D": {"file": "ignis/ignis.fbx", "height": 720}
```
[example_mods/models/readme.txt](example_mods/models/readme.txt) and [assets/shared/data/animations3D/readme.txt](assets/shared/data/animations3D/readme.txt) explain every option, and `example_mods` has characters, a stage and songs to try.

<a id="build"></a>
## Building
### Dependencies
* git
* (Windows-only) Microsoft Visual Studio Community
* (Linux-only) VLC
* Haxe (4.3.6 or greater)


(If you are using windows)
After installing git, it is RECOMMENDED that you open up a command prompt window and type the following
  ```sh
  curl -# -O https://download.visualstudio.microsoft.com/download/pr/3105fcfe-e771-41d6-9a1c-fc971e7d03a7/8eb13958dc429a6e6f7e0d6704d43a55f18d02a253608351b6bf6723ffdaf24e/vs_Community.exe
vs_Community.exe --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.Windows10SDK.19041 -p
  ```

head into the setup folder located in the root directory of this repository, and execute the setup script:
- ```Windows.bat```  for Windows.
- ```Unix.sh``` for Mac/Linux.


Run
   ```sh
   lime test <platform>
   ```
   where ```<platform>``` gets replaced with windows, linux, or mac (I also like to add ```-final``` flag, but you should be fine without it)

<p align="right">(<a href="#readme-top">back to top</a>)</p>

## Credits
Nover Engine only exists because of [P-Slice](https://github.com/Psych-Slice/P-Slice) by Mikolka9144 and its contributors, and [Psych Engine](https://github.com/ShadowMario/FNF-PsychEngine) by Shadow Mario and its team. Everyone is on the credits menu of the game.

The 3D model of the Week 1 stage was made by [SOAPYFELLA](https://open3dlab.com/project/47977f99-d789-4fa8-aae5-d1f04f9d2531/).

### AI disclosure
[Claude](https://claude.com/claude-code), an AI made by Anthropic, was used to make Nover Engine. It wrote much of the code that was added on top of P-Slice, along with things like the built-in 3D animations and parts of this README. Nova chose what to make, oversaw the work, and edited it where it was needed.

## License

Distributed under the Apache License 2.0. See [LICENSE](LICENSE) for more information.

<p align="right">(<a href="#readme-top">back to top</a>)</p>
