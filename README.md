# Guild Train

A small addon for World of Warcraft: Forever. Click the train, and a random guildmate who has opted in does `/train`.

![The train icon, its states and its sizes](docs/preview.png)

**Status:** version 0.4.0, a test build. Sending a train between two players has been tested only in a simulator so far.

## What does it do on my computer?

- **You start as Not available.** Nobody can train you until you opt in, and you can opt out at any time.
- **When a guildmate trains you,** your character does the `/train` emote. That is the only action the addon can make your character take.
- **It refuses trains** in combat, battlegrounds and arenas, for 60 seconds after your last one, and from anyone on your ignore list. You can change the 60 seconds.
- **You can send one train every 120 seconds.** The sender's own copy of the addon enforces this limit.

## What does it send?

The addon sends hidden addon messages through the game, to your guild or to one guildmate. It cannot reach the internet. The messages contain:

- whether you are available
- the name of the guildmate being trained
- your character's race and sex, so the sender hears the right voice
- your cooldown, or the reason you could not be trained, such as being in combat

It saves your settings, your availability and the times of your last trains on your own computer.

## Where do I look in the code?

| File | What it does |
|---|---|
| `GuildTrain/Core.lua` | Settings, guild roster, events and chat commands |
| `GuildTrain/Comm.lua` | Every message sent and received, and the checks on incoming ones |
| `GuildTrain/Train.lua` | Sending a train, and the rules for being trained |
| `GuildTrain/UI.lua` | The train on your screen |
| `GuildTrain/Options.lua` | The settings page and the minimap menu entry |

To see what another player can make your character do, read `ns.OnAddonMessage` in `Comm.lua`, then `ns.OnTrainRequest` in `Train.lua`.

## How do I install it?

1. On this page, choose **Code**, then **Download ZIP**.
2. Extract the zip, then copy the inner `GuildTrain` folder into `_forever_\Interface\AddOns` in your World of Warcraft folder.
3. Type `/reload` in the game.
4. Click the label under the train so it says Available.

Type `/gtrain` for the list of commands.

## Can I reuse or change this code?

The code is public so that you can read and review it. It has no open-source license, so all rights are reserved. [THIRD-PARTY.md](THIRD-PARTY.md) covers the parts that come from another project.

Guild Train is fan-made. It is not affiliated with or endorsed by Blizzard Entertainment.
