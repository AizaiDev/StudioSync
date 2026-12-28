# Studio Sync

Studio Sync is one Studio plugin that keeps each game's test places on that game's green `main`,
with nobody connecting Rojo. It knows the games in `studio-sync/Config.luau` out of the box:
CloudSeekers (`AizaiDev/CloudSeekers`), Flooded (`ExZeret/Flooded`) and Emblem Tales
(`EmblemTales/main`). Anyone can add their own game from the plugin, with no change to this
repository; see "Using it for your own game".

The places it syncs are not in this repository. Each game lists its own in a `studio-sync.json` at
the root of its repository, which only people with that game's token can read:

```json
{
	"places": {
		"<placeId>": { "label": "<name shown on the status pill>", "project": "default.project.json" }
	}
}
```

When a place opens, the plugin reads that file from every game you have a token for and syncs the
place if one of them lists it, through the project file named there. Any other place, a public
game's included, it leaves alone. Adding a place is a change to that game's `studio-sync.json`, and
reaches every Studio the next time the place is opened.

## Installing it

Download `StudioSync.rbxm` from the **Studio Sync** release on this repository's Releases page,
which CI rebuilds from every green `main`. In Studio, open the Plugins tab > Plugins Folder, put
the file there and restart Studio, which loads a plugin only at launch.

Then take the old per-game plugins out of that folder: `CloudSeekersSync.rbxm`, `FloodedSync.rbxm`
and `EmblemTalesSync.rbxm`. Left in, they sync the same places a second time and keep reading each
other's settings.

From a clone, the build script can put the plugin in Studio's plugins folder itself:

```bash
powershell -ExecutionPolicy Bypass -File scripts/build-plugin.ps1
```

The first time it runs in each place, Studio asks whether it may reach `api.github.com`; allow it.
If Studio also asks whether it may edit scripts, allow that too.

## Using it for your own game

Your game's repository needs four things, public or private:

- A Rojo project file, such as `default.project.json`, mapping the tree the way Rojo would.
- A `studio-sync.json` at the root listing the places to sync, as above.
- A GitHub Actions workflow named exactly `ci` that runs on pushes to `main`. The plugin syncs a
  commit only once that workflow passed on it, and waits while it has not run.
- A `main` branch, which is the branch it syncs.

Then make a fine-grained token for it, as "Tokens" describes, and in Studio:

1. Install the plugin and open one of the places your `studio-sync.json` lists.
2. Press **Add token**, type the repository as `owner/repo` and press Save.
3. Paste the token in the same box and press Save. Once GitHub accepts it, the plugin keeps the
   game and its token in this computer's plugin settings, and the place syncs from then on.

Each person who works on the game does the same once per computer. The plugin keeps an added game's
token under that repository, and also saves a pasted token for any other game on that computer the
token can read, which includes every public repository.
Type `-owner/repo` in the box to remove a game you added, with its token; a place of that game that is syncing stops.

The plugin names the game's attributes after the repository, ignoring letter case: the name in
lower case with each word capitalised, the separators dropped, then `Sync`, so `owner/my-game` and
`owner/My-Game` both write `MyGameSyncCommit`, and `owner/CoolGame` writes `CoolgameSyncCommit`. It
refuses a repository whose prefix another game already uses, or whose name is too long for
Roblox's 100-character attribute names. A public repository needs a token too: the plugin checks
`main` every 5 seconds, far past what GitHub allows without one.

## Tokens

The built-in game repositories are private, and each belongs to a different GitHub account, so the
plugin keeps one read-only token per account for them: `AizaiDev`, `ExZeret` and `EmblemTales`. A
game you add keeps its own token. Each person pastes
the tokens for the games they work on, once per computer; the plugin keeps them in that computer's
Studio plugin settings. The account's owner makes one token for the game and sends it privately to
the game's devs.

The token box opens by itself in two cases: when you have no tokens at all, and when you open a
place that has been synced before (it carries the game's `<prefix>Commit` attribute) for a game
whose token you do not have, or whose token GitHub refused. The toolbar's **Add token** button
opens it at any time, and its Close button closes it. Paste the token and press Save or Enter; the plugin works out which game it
belongs to. A place nobody has synced yet needs its first sync from someone who has the token.

The account's owner makes the token: in GitHub's Settings > Developer settings > Fine-grained
tokens, choose the account as the resource owner, only the game's repository, and Read on
Contents, Actions and Metadata. For the EmblemTales organization, an owner may also need to approve
it under the organization's Settings > Personal access tokens. Send a token in a private message,
never in a repository or a thread.

Any of those tokens also reads this repository, because it is public, which is how the plugin
updates itself.

## What it does

A pill in the bottom-left of the viewport shows what your Studio is doing: green when it matches
`main`, amber while it waits or works, red when it needs you, grey with Auto-sync off. Hover it for
the title of the commit the place matches and whether it is the latest `main`. Click it for the
full status and the last change list; the toolbar's **Status** button hides it.

It updates itself. The installed plugin is a small loader (`studio-sync-loader/`); the code that
syncs (`studio-sync/`) comes from this repository's `main` once its `ci` workflow is green, so a
change to it reaches every Studio at the next check. If that code fails to start, or does not
finish a check within a minute and a half, the plugin goes back to the version it was running and
prints why to Output; a version that finished a check is the one it starts with next time.
Reinstall the plugin only when Output says this repository has a newer loader.

While a synced place is open in Edit mode, it checks the game's `main` every 5 seconds. When the
`ci` workflow on `main`'s head commit is green, it writes what changed into that place, mapped
through the place's project file: new instances are created, edited scripts get their new source,
and an instance git removed since the last synced commit is removed too, unless it still holds
children. An instance kept for its children is reported on every sync after that, until someone
deletes it or git maps it again. It never touches assets, and it leaves alone a Studio-only folder
or script that shares a name with a new git script. Each sync prints its change list to Output.

Every five minutes it also compares the place with the commit it last synced, even when nothing
has landed, and puts back any script whose source has drifted, such as one an old Rojo serve
rewrote. That recheck touches script sources only, and creates and deletes nothing.

Every sync and recheck spreads its reading of the place over many frames, so Studio and a playtest
running in it do not freeze while it works.

It also keeps the place's materials ready to publish. Each `MaterialVariant` with texture maps needs a
texture pack, an asset Studio uploads by itself. When a place opens with many packs missing, Studio
uploads them all at once, Roblox's upload limit refuses most, and those materials are published
without their textures, although Studio still draws them. The plugin looks for materials with no pack
when a place opens and every five minutes after that. While it finds any, the pill in every Studio
that has the place open turns amber and starts with "Don't publish yet", and it looks again every
minute. About two minutes after the place opened it also starts putting them back: it sets one of a
material's maps again, which makes Studio upload that pack, one material every ten seconds, and it
waits five minutes after an upload that does not take. After three of those in a row Output names the
materials still without textures. In Team Create one Studio does the uploads for everyone, and none
does while auto-sync is off or paused. It changes no map, and it does not check `SurfaceAppearance`s or
`TerrainDetail`s.

It maps the tree the way Rojo does:

- `.luau` scripts, with `init` scripts and the `.server` and `.client` suffixes.
- `*.model.json` files: their class, boolean, number and string properties and attributes, and
  their children. A model that sets any other value, such as a `Vector3` or a `NumberSequence`, is
  left to Studio: the plugin only reports when the place has no instance of its class there.
- `*.meta.json` files setting boolean, number and string properties and attributes, and an
  `init.meta.json` giving a folder with no `init` script its class.
- Plain `.json` files as ModuleScripts that decode the file's text with `HttpService:JSONDecode`.
  Rojo writes the data as a table literal, so the first sync after a Rojo serve rewrites them once.

A property or attribute removed from a `meta.json` or `model.json` goes back to the class default,
or is cleared, at the next sync.

A place can sync part of a game through a project file of its own that maps only some files. A
node's `$path` may then name a folder's `init` script, such as `src/Thing/init.luau`: the plugin
maps that script alone, without the folder's other files, and the node's own children map beside
it. Rojo does not accept such a node, so only use it in a project file nobody serves. A node below
a service whose `$className` is `Folder` is a folder git owns, which the plugin makes when the place
lacks it; a node of any other class with no `$path` names an instance the place keeps itself, and
only its children are synced. Give each node of such a project `"$ignoreUnknownInstances": true`,
so the plugin never deletes the place's own instances beside the files it maps.

Some commits wait for you to press **Sync now**: one that removes more than 20 instances, one that
changes the project file and removes any, and one that changes the class of an instance git owned
to or from a class Studio cannot convert in place. The first sync in a place waits too when it
would change the class of a script or folder, create an instance beside a same-named Studio
instance it cannot convert, or delete scripts git no longer has inside folders git owns outright.
A held sync's status and Output name each path, and every commit after a held one waits behind it.

Every sync is one undo step. Undo it and auto-sync pauses for everyone in the place until someone
presses **Sync now** or Redo. **Sync now** always syncs and resumes auto-sync for everyone.

In Team Create only one Studio syncs at a time; the others see the change replicate. The toolbar's
**Auto-sync** button turns it off on your computer only.

## Attributes

Agents read and drive it through attributes on `ServerStorage`. Each game keeps the names its own
agent rules document, with its prefix: `CloudSeekersSync`, `FloodedSync` or `EmblemTalesSync`.

| Attribute | Meaning |
| --- | --- |
| `<prefix>Commit` | The `main` commit the place matches |
| `<prefix>At` | When that sync ran (`os.time()`) |
| `<prefix>Changes` | The last sync's change list |
| `<prefix>Kept` | JSON list of instances git removed that were kept for their children |
| `<prefix>Seen_<UserId>` | That person's Studio last checked `main` with Auto-sync on (`os.time()`) |
| `<prefix>Status_<UserId>` | What that person's Studio is doing or waiting on |
| `<prefix>Lock` | Which Studio is syncing; ignored after two minutes |
| `<prefix>Request` | Set to `os.time()` to check `main` now |
| `<prefix>Paused` | `true` pauses auto-sync for everyone; Sync now clears it |

A `<prefix>Seen_*` older than a minute means that Studio has closed or turned Auto-sync off.

## Working on it

The toolchain is pinned in `rokit.toml`; `rokit install` fetches it. CI runs:

```bash
stylua --check .
selene studio-sync studio-sync-loader
lune run tests/run
rojo build default.project.json -o StudioSync.rbxm
```

Each game's CI runs the parity check against its own projects, so a game change the plugin cannot
apply fails there. A change to the mapping here is checked against every game before it lands,
from a checkout of each game at its `main`:

```bash
lune run <StudioSync>/scripts/check-game-parity <StudioSync>/studio-sync default.project.json
```

It compares the plugin's map with `rojo sourcemap` and exits non-zero on any difference. Run it in
CloudSeekers (`default.project.json`), Flooded (`default.project.json hub.project.json`) and Emblem
Tales (each of its project files).

A game can also be built in, as a row in `GAMES` in `studio-sync/Config.luau`, so nobody has to type
its repository; it still needs a `studio-sync.json` in its repository. Keep place ids and names out
of this repository: it is public.
