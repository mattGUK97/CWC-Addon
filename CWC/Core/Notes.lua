local ADDON, CWC = ...

-- Release notes shown in the What's New window, newest first. Each item is a line of text, or a table
-- { text, sub = { ... } } for a line with indented details underneath.

CWC.RELEASE_NOTES = {
  {
    version = "0.11.1",
    intro = "Two fixes for the Armory.",
    sections = {
      {
        title = "Fixes",
        items = {
          "Hovering an item on the right of the Armory now shows their item first and yours second, the same as on the left.",
          "The 3D gear preview should no longer be stuck zoomed in on some characters.",
        },
      },
    },
  },
  {
    version = "0.11.0",
    intro = "The guild now has its own page on your character window.",
    sections = {
      {
        title = "New: the guild page",
        items = {
          { text = "Open your character window (C) and click the CWC icon under Statistics.", sub = {
            "Guild Links has our Discord, website, raid team, raid FAQ, soft reserves and Warcraft Logs. Click one, press Ctrl+C, then paste it into your browser.",
            "Who to Ask shows the Guild Master and Officers and whether they're online. If they're on an alt, it says which one to whisper.",
            "Raiding covers raid nights, sign-ups, loot and what to bring.",
          } },
          "Don't want it? Turn off Guild page on the character window in Settings.",
        },
      },
      {
        title = "Fixes",
        items = {
          "The arrows on CWC's scroll bars now line up with the bar.",
        },
      },
    },
  },
  {
    version = "0.10.1",
    intro = "The Armory is now strictly guild only.",
    sections = {
      {
        title = "Fixes",
        items = {
          { text = "Only Coping with Caffeine members can appear in the Armory and Raid Check.", sub = {
            "Inspect target has been removed. It could add players from outside the guild by accident.",
            "Any outsider it added is gone after this update.",
            "Inspect my group and My group only now skip anyone who isn't in the guild.",
          } },
        },
      },
    },
  },
  {
    version = "0.10.0",
    intro = "The Armory is here: look up anyone in the guild and see what they're wearing, even when they're offline.",
    sections = {
      {
        title = "New: the Armory",
        items = {
          { text = "A new Armory page in the menu on the left, with everyone's gear, talents and a 3D view.", sub = {
            "Hover any item for its full tooltip. Anything missing an enchant is pointed out.",
            "The Talents tab shows both specs.",
            "You and anyone close by are drawn exactly as you look. Everyone else gets a gear preview: the right race in the right gear, with your character's sex, face and hair.",
          } },
          "On the Roster, View in Armory opens the character you've picked.",
          "Your gear and talents are now shared with guild mates who have CWC. Each character appears once it logs in with 0.10.0.",
        },
      },
      {
        title = "New for officers: Raid Check",
        items = {
          { text = "One table with everyone's item level, green items, missing enchants and empty slots.", sub = {
            "Click a heading to sort, hover a row for the details, or click it to open that character.",
            "My group only narrows it to your party or raid. Inspect my group fills in guild mates who aren't sharing their gear.",
          } },
        },
      },
    },
  },
  {
    version = "0.9.17",
    intro = "See who can open UBRS without asking in chat, and guild sharing that doesn't lose things along the way.",
    sections = {
      {
        title = "New: who has the UBRS key",
        items = {
          { text = "CWC now knows who has the Seal of Ascension, the ring that opens Upper Blackrock Spire.", sub = {
            "On the Roster, a small key next to a name means they have it. If it's faded, it isn't on them, so it's probably in the bank.",
            "Click UBRS key at the top of the Roster to see only key holders.",
            "Raids has a new Upper Blackrock Spire card. It lists every key holder with whoever's online at the top, and shows how to get your own.",
          } },
          "Guild mates show up once they've updated to 0.9.17 and logged in on that character.",
        },
      },
      {
        title = "Fixes",
        items = {
          { text = "Guild sharing is more reliable.", sub = {
            "CWC could send messages faster than the game allows, and the game quietly threw some away. Long recipe lists and accounts with lots of alts were the most likely to lose something.",
            "CWC now keeps to the game's limit and sends anything that was refused again.",
            "The game can block addon messages in dungeons and raids. CWC now waits and shares your updates afterwards.",
          } },
          "Long lines on the Raids page now wrap instead of ending in \"...\".",
          "New: /cwc sync shows how sharing is going, to help with any problems.",
        },
      },
    },
  },
  {
    version = "0.9.16",
    intro = "Roles on the Statistics page now work, and new recruits get a smoother start.",
    sections = {
      {
        title = "Fixes",
        items = {
          { text = "Specs and roles now show up.", sub = {
            "WoW: Forever stores talents differently from Classic, so CWC couldn't read them and every spec was blank.",
            "CWC now reads your talent points from the new system and shows your spec with the split, like Marksmanship (5/31/15).",
            "Statistics counts tanks, healers, DPS and feral druids again. Guild mates appear in the counts once they've updated to 0.9.16 and logged in.",
          } },
          { text = "Joining the guild while CWC is running now works properly.", sub = {
            "Before, a recruit who installed CWC before their invite didn't show up for anyone until they reloaded.",
            "Now CWC switches on as soon as you join: it shares your character, catches you up on the guild's data and opens setup.",
          } },
        },
      },
      {
        title = "Changes",
        items = {
          "If you're not in a guild yet, CWC no longer shows a popup. A short line in chat says it will start once you've joined Coping with Caffeine.",
          "New: /cwc talents shows the talent points CWC can see, to help with any spec problems.",
        },
      },
    },
  },
  {
    version = "0.9.15",
    intro = "No more update popup. CWC now tells you about new versions with a short message in chat.",
    sections = {
      {
        title = "Changes",
        items = {
          { text = "Update notices are quieter.", sub = {
            "When a newer CWC is out, you'll see one line in chat instead of a popup in the middle of your screen.",
            "The line comes back every 30 minutes until you update, never in combat.",
            "The CWC window still shows a banner, and its How to update button explains both ways to update.",
          } },
          "Update messages now point to the CurseForge app first. Manual downloads from the website still work.",
          "Settings > About mentions CurseForge, and its box grows if the text needs more room.",
        },
      },
    },
  },
  {
    version = "0.9.14",
    intro = "CWC is now on CurseForge, so updating is one click.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "CWC is on CurseForge.", sub = {
            "Install it once from the link in the guild Discord, then update with one click in the CurseForge app.",
            "Delete your old CWC folder before installing from CurseForge. Your settings and saved data aren't affected.",
          } },
        },
      },
      {
        title = "Changes",
        items = {
          "The message shown to players outside the guild is now shorter.",
          "Added the licence for the Cinzel font.",
        },
      },
    },
  },
  {
    version = "0.9.13",
    intro = "Level 60 and role counts in Statistics, no more chat spam when someone logs off, and tighter guild-only sharing.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "Statistics now shows Level 60 and roles.", sub = {
            "How many characters are level 60, split into mains and alts.",
            "How many tanks, healers and DPS the guild has, from each character's talents, and how many of each are level 60.",
            "Feral druids are counted on their own, because they can tank or deal damage.",
          } },
        },
      },
      {
        title = "Fixes",
        items = {
          "No more \"No player named ... is currently playing\" spam in chat when someone logs off while CWC is catching them up.",
          "Alts that aren't in Coping with Caffeine are no longer shared with the guild, and any that were shared before are removed from everyone's roster.",
          "CWC now only accepts data sent directly to you from members of the guild, and an officer's approvals, edits and removals must come from that officer.",
        },
      },
    },
  },
  {
    version = "0.9.12",
    intro = "Coping with Caffeine has its own website: copingwithcaffeine.com",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "The guild has a new home page at copingwithcaffeine.com.", sub = {
            "Get CWC updates from copingwithcaffeine.com/CWC-Addon.",
            "Join the guild Discord at copingwithcaffeine.com/discord.",
          } },
          "The update reminder, Copy download link and Settings now point to the new address. Old links still work and forward there.",
        },
      },
    },
  },
  {
    version = "0.9.11",
    intro = "Sharper edges: buttons, boxes and cards no longer lose parts of their borders.",
    sections = {
      {
        title = "Fixes",
        items = {
          "Borders on buttons, boxes and cards always draw in full, at any window size, UI scale or scroll position.",
          "Scrolling moves in whole screen pixels, so lists stay crisp while you scroll.",
        },
      },
    },
  },
  {
    version = "0.9.10",
    intro = "Fixes the CWC window, which opened empty in 0.9.9. Everything from 0.9.9 is below.",
    sections = {
      {
        title = "Fixes",
        items = {
          "The CWC window opens properly again, with the roster, lists and settings.",
          "No more stray bar across the top of the screen.",
        },
      },
    },
  },
  {
    version = "0.9.9",
    intro = "See what your guild mates can craft, clearer text throughout, and a few important fixes.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "Recipes: see exactly what a guild mate can craft.", sub = {
            "Pick a character on the Roster and click View recipes under any of their professions on the right.",
            "Search the list, hover a recipe to see the item, and shift-click to link it in chat.",
            "Open each of your own profession windows once after updating, so CWC can share your recipes with the guild.",
          } },
          "Easier to read: clearer, slightly larger text across the roster, the character card and the sidebar.",
          { text = "Every character now needs a status.", sub = {
            "If a character isn't tagged as a main or an alt, CWC asks at login until it is.",
            "Alts are linked to the main on the same account automatically.",
          } },
        },
      },
      {
        title = "Fixes",
        items = {
          "Alts no longer show as an alt of themselves. Existing ones are corrected when you log in.",
          "Spec now shows on the character card, worked out from your talent points.",
          "Buttons and borders no longer lose their edges at some window sizes and UI scales.",
          "CWC no longer posts a message in chat when it saves your professions.",
        },
      },
      {
        title = "Heads up",
        items = {
          "While you're on an old version, CWC now reminds you in red in chat every 15 minutes until you update.",
          "This update adds new files, so restart the game fully rather than using /reload.",
        },
      },
    },
  },
  {
    version = "0.9.8",
    intro = "Scroll bars throughout CWC, a window that copes with any size, and editable Kill on Sight and Blacklist entries.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "Officers and the Guild Master can now edit Kill on Sight and Blacklist entries.", sub = {
            "Click Edit on any entry to fix a typo in the name or change the reason, without removing and re-adding it.",
            "The change goes to everyone in the guild with CWC, and the entry shows who edited it.",
          } },
          { text = "Scroll bars wherever a list can grow.", sub = {
            "Kill on Sight and Blacklist now list every entry, however many there are.",
            "The Roster, the character card's professions, Statistics, Settings and the Raids page all scroll too.",
            "Drag the gold bar, click above or below it, use the arrows or the mouse wheel.",
          } },
        },
      },
      {
        title = "Fixes",
        items = {
          "Resizing the window no longer pushes Settings cards off the bottom. The Tools buttons rearrange to fit the width.",
          "The Tabard page now shows your whole character by default, rather than cutting off the head and feet.",
        },
      },
      {
        title = "Heads up",
        items = {
          "Edits only reach guild mates on 0.9.8 or newer, so please update.",
          "This update adds a new file, so restart the game fully rather than using /reload.",
        },
      },
    },
  },
  {
    version = "0.9.7",
    intro = "The Raid page now shows the WoW: Forever raids and tracks your Onyxia attunement, and there's a new Tabard page to show off the guild colours.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "The Raid page is now Raids: Onyxia's Lair, Hyjal Summit and The Barrow Deeps.", sub = {
            "Each raid shows how many players it needs, how many bosses it has and when it opens.",
            "Onyxia's Lair shows whether you're attuned. If you're not, it shows your next step: who to talk to, where they are and what to do.",
            "All 16 steps of the Alliance attunement are listed and ticked off as you finish them.",
            "Guild Attunement lists who in the guild is attuned and who is working on it.",
          } },
          { text = "New Tabard page: the guild tabard in 3D on your own character.", sub = {
            "Drag to turn it, scroll to zoom and right-drag to move it, or use the buttons.",
            "Tick Tabard only to hide your other gear.",
          } },
        },
      },
      {
        title = "Fixes",
        items = {
          "The character card's professions no longer run off the card when the window is short. Scroll the list to see the rest.",
          "High Order Skyborne now has a race icon on the roster and in Statistics.",
        },
      },
      {
        title = "Heads up",
        items = {
          "Raid sign-ups, roles and raid nights are now organised on the guild Discord.",
          "Guild Attunement only shows guild mates who are on this version or newer.",
          "This update adds new files, so restart the game fully rather than using /reload.",
        },
      },
    },
  },
  {
    version = "0.9.6",
    intro = "Adding someone to Kill on Sight now takes a couple of clicks, and the roster can be laid out the way you like.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "Add to Kill on Sight from the right-click menu:", sub = {
            "Target a Horde player, right-click their target frame (or focus frame) and choose Add to Kill on Sight.",
            "They're added as a request for the Guild Master or an Officer to approve, with where you spotted them as the reason.",
            "Only shows for Horde players, and won't add someone who's already on the list.",
          } },
          "New Role column on the roster: Guild Master, Officer or Member.",
        },
      },
      {
        title = "New",
        items = {
          { text = "Choose your roster columns with the new Columns button on the Roster page:", sub = {
            "Untick a column to hide it.",
            "Use - and + to change a column's width, or drag the edge of a column heading.",
            "Reset to default puts everything back.",
            "Your choices are saved for you only and don't change anyone else's roster.",
          } },
        },
      },
      {
        title = "Heads up",
        items = {
          "The CWC window opens a little wider by default to fit the new column. If a column doesn't fit, the roster tells you, so you can hide or narrow one.",
          "This update adds a new file, so restart the game fully rather than using /reload.",
        },
      },
    },
  },
  {
    version = "0.9.5",
    intro = "Everyone now sees the latest details for every guild mate, even people you haven't been online with. This update also adds the What's New window you're reading now.",
    sections = {
      {
        title = "Highlights",
        items = {
          { text = "Catch-up when you log in: an online guild mate passes on everything you missed while you were away.", sub = {
            "Other guild mates' latest levels, professions and details, not just the characters of the people online.",
            "Kill on Sight and Blacklist entries, approvals and removals.",
          } },
          "Newest data wins: an older copy of a character's details can never replace a newer one.",
          "Quieter guild channel: one guild mate handles your catch-up instead of everyone at once, and only sends what changed since you last synced.",
          "The character card shows how fresh each character's details are, for example \"Updated 2 hours ago\".",
        },
      },
      {
        title = "New",
        items = {
          { text = "What's New: this window opens once after each update.", sub = {
            "Tick Don't Show on Login to stop it opening by itself.",
            "Open it any time from Settings > Tools > What's New, the What's new button in the CWC header, or /cwc whatsnew.",
          } },
          "Refresh guild data (Settings > Tools) now asks for a full catch-up, not just recent changes.",
        },
      },
      {
        title = "Heads up",
        items = {
          "Catch-up only reaches people on 0.9.5 or later, so guild mates on older versions still need to update. CWC prompts them automatically.",
        },
      },
    },
  },
  {
    version = "0.9.4",
    intro = "More reliable Kill on Sight alerts, with ideas from the Kill on Sight addon by Milestorme.",
    sections = {
      {
        title = "Highlights",
        items = {
          "Visible nameplates are re-checked every few seconds and when you zone in, so a target already on screen is caught.",
          "Each Kill on Sight target alerts once per visit, and again only after 20 seconds out of sight.",
          "A chat reminder, once per session, if enemy nameplates are switched off.",
        },
      },
      {
        title = "Changes",
        items = {
          "Kill on Sight alerts are off in dungeons, raids, battlegrounds and sanctuaries, and only fire for hostile players.",
          "New setting: mute Kill on Sight alerts in neutral goblin towns.",
        },
      },
      {
        title = "Fixes",
        items = {
          "WoW: Forever names written as First-Last are now matched as First Last everywhere: alerts, guild sync and the character scan.",
        },
      },
    },
  },
  {
    version = "0.9.3",
    sections = {
      {
        title = "Highlights",
        items = {
          "The Guild Master and Officers can remove approved Kill on Sight and Blacklist entries.",
          { text = "Blacklist alerts when a blacklisted player contacts you directly:", sub = {
            "a whisper, a group invite, being in your group, a trade window, or mail.",
          } },
          "A tidier, narrower character card that wraps long details instead of cutting them off.",
        },
      },
    },
  },
}
