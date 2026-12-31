package novasthings.options;

import options.BaseOptionsMenu;
import options.Option;

/** Turns off the secrets that were already found. It isn't on the menu until there's one. **/
class SecretSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('secret_menu', 'Secret');
		rpcTitle = 'Secret Menu';

		if (ClientPrefs.data.spookyDanceFound)
			addOption(new Option('Spooky Dance',
				"It's a spooky month! If unchecked, 3D opponents won't do the dance on the stages of the Spooky Kids.",
				'spookyDance',
				BOOL));

		super();
	}
}
