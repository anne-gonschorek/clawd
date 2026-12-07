# Clawd

A tiny pixel pet for your Mac desktop that keeps you company while you work with Claude Code. It shows you which chats are running and which need you, reminds you to drink water and take breaks, and has a little house to go home to.

I built it for my own desk with Claude Code, one small round at a time. This copy is set up so you can run it yourself. It works on its own, and does more if you also run my [check-in widget](https://github.com/anne-gonschorek/checkin-widget).

Clawd is an unofficial fan project. It isn't made, endorsed or supported by Anthropic.

![Clawd's house, with a string of souvenirs from finished projects](screenshots/house.png)

## What you get

- **A dust bunny for each running chat.** Up to six, one for each Claude Code chat in the Claude desktop app that's working or was active in the last 15 minutes. One that needs you steps forward under a red "!". Hover a dust bunny for the chat's name, click it to open the chat.
- **A nudge when a chat needs you.** With the hook below, Clawd says when a chat is waiting on you. Finished chats stay quiet, but every fourth one in a day earns Clawd a big brain for 10 minutes.
- **Breaks and water.** One bubble each when they're due, and only while you're at the keyboard. Ignore the break and Clawd slowly wilts until you click it. Four breaks in a day earns a medal and a victory lap.
- **Little things to do.** Double-click Clawd to type a line that opens as a new Claude chat (it's on your clipboard too). Press and hold for a note of today's finished chats, next meeting and wins. Drop files on Clawd to copy them into `~/Inbox`, if you have that folder.
- **A house to go home to.** The house sits on your desktop behind your windows. Click it to send Clawd in or out, or right-click and pick "Where's Clawd": out and about, at home, or out only while the Claude app is in front.
- **Where you are.** Right-click and tell Clawd what this Wi-Fi is. At the office it sits at a laptop and types when you type; on a network you haven't named it has a drink at a café table; at home it lounges in a hammock and goes indoors from 18:00.
- **Moments.** A hill to push a giant sweet up on Wednesdays, office lunch, hide and seek after a chat finishes, a pile-up nap when your last chat is done, and a visitor who stays at the house each week.

| | |
|---|---|
| ![Clawd at its desk, with a chat waiting on you](screenshots/chats.png) | ![The breather finder on a busy day](screenshots/breather.png) |
| ![The to-do conga](screenshots/conga.png) | ![Knitting through a meeting](screenshots/knit.png) |

## Set it up

You need macOS 13 or later on Apple silicon, the Xcode command line tools (`xcode-select --install`) and Python 3 for the hook.

1. Build and start Clawd:

   ```bash
   sh build.sh
   ```

   It builds `Clawd.app`, signs it for your Mac, installs it in `~/Applications` and starts it. If you have a launch agent called `local.clawd.pet`, it restarts that instead. Only one Clawd runs at a time, so when you rebuild without the launch agent, quit Clawd first (right-click, Quit), then run `sh build.sh` again.

2. To start it at login, add `Clawd.app` under System Settings, General, Login Items.

3. To hear from Claude Code, add the hook to `~/.claude/settings.json`, with the full path to your copy of `hook.py`:

   ```json
   {
     "hooks": {
       "Stop": [
         { "hooks": [{ "type": "command", "command": "python3 /path/to/clawd/hook.py done" }] }
       ],
       "Notification": [
         { "matcher": "permission_prompt|elicitation_dialog",
           "hooks": [{ "type": "command", "command": "python3 /path/to/clawd/hook.py needs" }] }
       ]
     }
   }
   ```

   If you already have hooks, add these entries to your lists. The matcher limits "needs you" to permission asks and questions from Claude, so an idle chat stays quiet.

4. Right-click Clawd, choose "This Wi-Fi (...) is" and pick home, office or elsewhere. Recent macOS versions may hide the Wi-Fi name from apps without location access, which Clawd doesn't ask for. If so, that menu item doesn't show and Clawd stays at its café table.

Good to know: breaks default to every 50 minutes (change it in the right-click menu) and water to every 45 (change it with `defaults write local.clawd.pet waterMins -int 30`, then restart Clawd). The dust bunnies and chat links read the Claude desktop app's own chat files. In Claude Code in a terminal, the hook still works, but the big brain and hide and seek need the desktop app, and Clawd says each finished chat out loud, names it by its project folder and has no link to open.

## On its own, or with the check-in widget

Clawd reads the widget's files in `~/.checkin/` when they're there and skips those features when they're not.

| On its own | With the [check-in widget](https://github.com/anne-gonschorek/checkin-widget) |
|---|---|
| Dust bunnies, chat nudges, breaks, water, clicks, double-click to ask Claude, the house and Wi-Fi places | Quiet in meetings: knitting a scarf, a stretch after two hours of back-to-back calls, a heads-up note with two prep questions before each meeting, a breather on a packed day |
| The hill, office lunch, hide and seek, the pile-up and the week's visitor | The Friday show with your week's numbers, streak gear for each week of check-ins, a sprout that grows with the streak, a coffee after a run of low-energy days, rain or a shooting star over the house |
| Dropping files into `~/Inbox` | A sweet to catch for every to-do you tick (Clawd grows at 3, 6 and 10), a conga for three in 15 minutes, souvenirs on Fridays, a paper plane when a project is done, files dropped into a project's folder |
| | A clipboard on the widget when a check-in is missing, a nudge to shut down at 17:30, stickers, the postcards album in the red postbox, and a hop along the widget's clock on the hour |

## Talk to Clawd

Anything can make Clawd speak: write a line to `~/.claude-pet/inbox`. A prefix changes what it does.

| Prefix | What Clawd does |
|---|---|
| (none) | Says the line and hops |
| `nap:` | Says it and curls up for a nap |
| `cheer:` | Says it and stays happy for longer |
| `perch:` | Climbs onto the check-in widget and waits |
| `lap:` | Peeks over the widget, then runs a victory lap with confetti |
| `bus:` | Leaves for the weekend, back on Monday morning or as soon as a new line arrives |
| `hop:x,y;x,y` | Hops along those screen points (the widget sends its clock digits) |
| `chat:<link> text` | What `hook.py` writes: the text plus the chat it came from |
| `play:<moment>` | Plays a moment now, to try it: `conga`, `hide`, `hill`, `lunch`, `plane`, `scarf`, `camp`, `pile`, `show`, or a house scene: `leave`, `visitorIn`, `visitorOut`. Moments don't play while Clawd is at home. |

For example: `echo "cheer:you shipped it" > ~/.claude-pet/inbox`.

## How it's built

| Part | What it is |
|---|---|
| `pet.swift` | The whole pet: sprites as rows of letters, about 8 frames a second, one file, using Apple's own frameworks only (AppKit, plus CoreWLAN for the Wi-Fi name and WebKit for the postcards album). |
| `hook.py` | The Claude Code hook. It finds the chat's title and link in the Claude app's files and writes them to Clawd's inbox. |
| `build.sh` | Builds `Clawd.app`, installs it in `~/Applications` and restarts it. |

Clawd keeps its settings under `local.clawd.pet` and its inbox in `~/.claude-pet/`.

## How I built it with Claude Code

- **A weekly workshop.** Every week an agent drafted a page of new ideas for Clawd. I kept, tweaked or skipped each one, and the picks got built. My taste notes from each round fed the next. You'll see my name and the dates of my calls in the comments.
- **Tied to something real.** Most animations answer something in my day, like a finished chat, a meeting or a missed break.
- **Checks built in.** `~/Applications/Clawd.app/Contents/MacOS/Clawd --check` runs the self-checks. `Clawd --render-moment <name> <frame> <file.png>` draws any moment to an image without starting the pet, which is how the pictures here were made.

To stop Clawd, right-click it and choose Quit. To remove it, delete `~/Applications/Clawd.app` and `~/.claude-pet`.
