# config.json

riskell's settings file is `~/.config/riskell/config.json` (`RISKELL_CONFIG` points a second instance at another one). It is watched and applied live, except `wm`, `scale` and `disabledExtensions`, which are read at launch. A missing file means the defaults; a file that is not valid JSON is ignored until it is valid again. The layout (which atom is on which bar) lives in `layout.json`, not here.

## The keys

| Key | Meaning |
|---|---|
| `wm` | Window manager: `"auto"` (default), `"omniwm"`, `"yabai"`, `"aerospace"`, `"none"` or `"command"`. |
| `theme` | Colour scheme id (bundled or a file in `themes/`). The editor's theme picker writes it. Applies live. |
| `gestures` | `"off"` (default) or `"riskell"` for the three-finger swipe, the overview swipe and the scroll guard. Needs the Accessibility permission. See [GESTURES](GESTURES.md). |
| `display` | Which screen the bars live on: `"auto"` (default), `"main"`, `"primary"` or a screen name. |
| `scale` | Layout scale. Absent = automatic from the bar's height. Applies on restart. `RISKELL_SCALE` overrides it. |
| `spacing` | Edge gap, window gap and corner roundness (below). Absent = the defaults. Applies live. |
| `disabledExtensions` | A list of ids of installed extensions (as `risk ext list` prints them) that must not load, for example `["gpu-load"]`. Read at launch: restart after changing it. The way back from an extension that misbehaves. |
| `location`, `pills`, `wmCommand` | Weather, script pills, the command backend (see the other docs). |
| `usage` | The usage sources. Every one is off by default. See the table below. |

Inside `usage`:

| Key | Meaning |
|---|---|
| `claude` | `true` turns on the usage atom from Claude Code's local session logs: token counts only, no credentials, no network. |
| `claudeLimits` | Opt-in, only with `claude`. `true` also shows your plan's real limits: riskell reads the Claude Code login token from the login keychain and asks Anthropic's usage endpoint. This is unofficial. Anthropic's terms do not allow using that token in other tools, so the account could be restricted. |
| `opencode` | Opt-in: OpenCode Go usage, from one of two sources. `true` reads the Go API key OpenCode keeps in `~/.local/share/opencode/auth.json` (the `opencode-go` entry, written by `opencode auth login`) and asks opencode.ai's Go usage endpoint; nothing else in that file is read. If you would rather not let riskell read the key, `{ "workspace": "wrk_…", "profiles": "~/Library/Application Support/zen/Profiles" }` reads the opencode.ai session cookie from a browser profile in the `profiles` folder (Zen by default) and calls opencode.ai's console; that session expires, and then the card asks you to sign in again. The workspace id must be `wrk_` followed by 6 to 64 letters or digits; an empty id turns it off. |
| `fiveHourTokens`, `sevenDayTokens` | Optional numbers: the limits the gauges are measured against, which make the atom show a real percentage. Without them it shows the tokens used (the running 5-hour session and the last 7 days), because the logs hold counts, not your plan's limits. |

Hand-editing `claudeLimits` or `opencode` is the same consent as the installer's question: the installer writes these keys only after you
say yes.

Each source is asked at most every 5 minutes, and only while the atom is on a showing bar; hiding and showing the bar asks nothing new. A
reading is dimmed once it is 15 minutes old and no longer shown after a day. When a request gives nothing, the card says why in one line
(not signed in, refused, asked too often with the time of the next try, or no answer). A "too often" answer is waited out as the service asks.

## `spacing`

All values are design units (the layout's own units; the scale multiplies them for the windows). Each is optional; a value outside its range is clamped.

| Key | Default | Range | What it is |
|---|---|---|---|
| `edgeGap` | 8 | 4 to 24 | Gap from a bar to the screen edge. |
| `windowGap` | 6 | 0 to 24 | Room between a bar and the tiled windows (the window manager's outer gaps, see BARS.md). |
| `radius` | 11 | 6 to 18 | Corner roundness of islands and bars; cards use radius + 2. |

```json
{ "spacing": { "edgeGap": 12, "windowGap": 8, "radius": 14 } }
```

The island gap is not in this file: it is the layout's `gap` in `layout.json` (2 to 16, default 8), changed with the editor's SPACING & SIZE card.

## `scale`

A number from 0.5 to 2.0 in steps of 0.05, or absent for automatic. The editor's SPACING & SIZE card writes it; it applies on the next launch.

```json
{ "scale": 1.25 }
```

## Editing by hand

Save the file and the change applies within about a third of a second. A file that is not valid JSON is ignored until it is fixed.
