--!strict
-- The first-join tutorial, in order. This module is only the script: ServerScriptService.ApacheTutorial runs each step (by Id)
-- and StarterPlayerScripts.ApacheTutorial draws it. To reword a lesson, edit it here.
--   Goal  = how many times it has to be done
--   Mode  = the weapon the step is about: until it's in hand, only "draw it" is shown
--   Keys  = needs a keyboard. Touch has no dash, weave or block button yet, so those steps are left out there
--   Lines = { key, text }. key = an action from Config.Keys (shown as the player's own key), "WASD", "AD", "SPACE", "LMB",
--           or "" for a plain line. Touch = other lines for touch screens.
--   Note  = a smaller line underneath
return {
	Steps = {
		{ Id = "Move", Title = "FIND YOUR FEET", Goal = 1, Lines = { { "WASD", "Walk to the red circle" }, { "Sprint", "Hold to sprint" } },
			Touch = { { "", "Walk to the red circle" } } },
		{ Id = "Dash", Title = "DASH", Goal = 1, Keys = true, Lines = { { "Dash", "Dash the way you're moving" } } },
		{ Id = "Vault", Title = "OVER THE WALL", Goal = 1, Lines = { { "SPACE", "Run at the wall and jump to vault it" } } },
		{ Id = "Gun", Title = "THE REVOLVER", Goal = 3, Mode = "Gun", Lines = { { "LMB", "Shoot down the three dummies" }, { "Reload", "Reload" } },
			Touch = { { "LMB", "Shoot down the three dummies" } }, Note = "Head shots hurt more. Sprinting and jumping throw your aim off." },
		{ Id = "Backstab", Title = "THE BLADE", Goal = 2, Mode = "Knife", Lines = { { "LMB", "Stab him in the back: double damage, and he bleeds" } },
			Note = "Up close the revolver locks. Blade or knuckles comes out, whichever you used last." },
		{ Id = "Weave", Title = "WEAVE", Goal = 2, Mode = "Knife", Keys = true, Lines = { { "Defend", "Press as he swings, and the hit misses you" } },
			Note = "Then strike back at once: after a weave, your next slash counts as a backstab." },
		{ Id = "Combo", Title = "THE KNUCKLES", Goal = 1, Mode = "Knuckles", Lines = { { "LMB", "Walk into him and land three punches in a row" } },
			Note = "Two hold him there, the third throws him. Into a wall, he's stunned." },
		{ Id = "Guard", Title = "BLOCK", Goal = 3, Mode = "Knuckles", Keys = true, Lines = { { "Defend", "Hold to block his punches" } },
			Note = "Tap it just before a punch lands to parry. Knuckles also take less damage." },
		{ Id = "Duel", Title = "YOUR CHOICE", Goal = 1, Lines = { { "", "Now he fights for real. Put him down your way." } } },
	},
	Done = { Title = "YOU'RE READY", Lines = { { "Journal", "Your journal: missions that pay coins, and every weapon move" }, { "Armory", "The Armory: spend coins on skins and trails" }, { "Map", "See the map" } },
		Touch = { { "", "Missions pay coins. Spend them in the Armory." } },
		Note = "Forgot a move? The journal's WEAPONS page shows them all. You can replay this tutorial from there too." },
	-- shown until the step's weapon is in hand
	Draw = { Gun = "Draw the revolver", Knife = "Flip out the blade", Knuckles = "Fold it into knuckles" },
	-- what went wrong
	Miss = {
		front = "HIS BACK, NOT HIS FACE",
		early = "TOO EARLY: WAIT FOR THE RING TO CLOSE",
		late = "TOO LATE: PRESS AS THE RING CLOSES",
		guard = "HOLD IT BEFORE THE PUNCH LANDS",
		gunonly = "USE THE REVOLVER ON THIS ONE",
	},
}
