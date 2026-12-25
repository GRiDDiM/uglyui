# Uggo Link: connect Uggo to your own AI

Uggo works offline. WoW addons can't go on the internet, so Uggo never connects to anything by himself.
**Uggo Link** is a small framework in Ugly Uggo AI (folder `UggoAI`) that lets *your own* companion addon feed him
messages from something outside WoW (your AI, a Discord bot, a home server) and queue replies back.
Without a companion it does nothing and shows nothing.

You need three pieces:

| Piece | Where it runs | What it does |
|---|---|---|
| Uggo Link (`UggoLink.lua`) | WoW, part of UglyUI | Window (`/uggo link`), "you've got mail" nudge, passes on questions Uggo can't answer |
| Your companion addon | WoW, your own folder | A *provider*: reads an inbox file, queues replies in SavedVariables |
| Your sync | Your PC, outside WoW | Reads the replies from SavedVariables, talks to your AI, writes the inbox file |

Mail moves on `/reload` or logout: WoW only writes SavedVariables then, and only reads addon files at load.

## 1. Companion addon

Name the folder anything that does **not** start with `UglyUI_` (for example `MyAI_UggoLink`), so UglyUI
updates never touch it.

`MyAI_UggoLink.toc`
```
## Interface: 16001
## Title: My AI Uggo Link
## OptionalDeps: UglyUI, UggoAI
## SavedVariables: MyAIUggoLinkDB

Inbox.lua
Provider.lua
```

`Inbox.lua`: written by your sync, never by hand.
```lua
MYAI_INBOX = {
  synced = "Dec 14 3:04 PM",
  acked = { ["wow-1734200000-0042"] = true },        -- outbox ids your sync delivered
  messages = {
    { id = 1, from = "ai", name = "MY AI", t = "3:04pm", body = "Hi Uggo!" },
  },
}
```

`Provider.lua`
```lua
local INBOX = MYAI_INBOX or { messages = {}, acked = {} }
local function DB() MyAIUggoLinkDB = MyAIUggoLinkDB or { outbox = {}, missed = {}, seen = 0 } return MyAIUggoLinkDB end

UGGO_LINK_PROVIDERS = UGGO_LINK_PROVIDERS or {}
table.insert(UGGO_LINK_PROVIDERS, {
  id = "myai", name = "My AI",
  messages = function()
    local out = {}
    for _, m in ipairs(INBOX.messages) do out[#out + 1] = { id = m.id, name = m.name, text = m.body, time = m.t, mine = m.from == "me" } end
    for _, o in ipairs(DB().outbox) do out[#out + 1] = { mine = true, pending = true, time = "waiting", text = o:match("~.-~(.*)$") } end
    return out
  end,
  send = function(target, text)                      -- one line per message: id~target~text
    table.insert(DB().outbox, ("wow-%d-%04d~%s~%s"):format(time(), math.random(0, 9999), target, (text:gsub("~", "-"))))
    return true
  end,
  missed = function(q) table.insert(DB().missed, q) return true end,   -- Uggo couldn't answer: ask your AI
  status = function() return "last sync: " .. (INBOX.synced or "never") end,
  unread = function() local n = 0 for _, m in ipairs(INBOX.messages) do if m.id > DB().seen then n = n + 1 end end return n end,
  seen = function() for _, m in ipairs(INBOX.messages) do DB().seen = math.max(DB().seen, m.id) end end,
})

-- drop what the sync already delivered
local f = CreateFrame("Frame") f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name)
  if name ~= "MyAI_UggoLink" then return end
  local db = DB()
  for i = #db.outbox, 1, -1 do if INBOX.acked[db.outbox[i]:match("^([^~]*)~")] then table.remove(db.outbox, i) end end
end)
```

Optional provider fields: `targets()` returns `{ {key, label}, ... }` for a "To:" picker (rooms, people), and
`sync()` replaces what the SYNC button does (by default `/reload`).

## 2. The sync (outside WoW)

Any language and any schedule. Every few minutes it should:

1. Read `WTF\Account\<ACCOUNT>\SavedVariables\MyAI_UggoLink.lua`. WoW writes your `outbox` and `missed`
   lists there as plain Lua string arrays (`"wow-…~target~text",`). Unescape `\"`, `\\` and `\ddd`, and turn `||` into `|`.
2. Send new outbox lines to your AI or service. Remember the ids you delivered.
3. Write `Interface\AddOns\MyAI_UggoLink\Inbox.lua` (UTF-8 **without** BOM) with the newest messages and the
   delivered ids in `acked`. Escape `\` and `"`, put everything on one line, and double every `|`.
4. Keep secrets (API keys) in the sync's own config, **never** in the addon or SavedVariables.

## 3. Rules that keep it safe

- Never put API keys, passwords or tokens in addon files or SavedVariables.
- Your AI should only *talk*. Don't let anything coming back through the inbox run code or press buttons in game.
  Addons that automate gameplay break Blizzard's rules.
- Uggo's built-in answers stay offline and fact-checked. Treat AI answers as suggestions and label them as AI.

## What Uggo knows, and how to train him

- **Built in:** a checked list of answers plus answers learned from real questions players asked him. They ship with UglyUI
  (`UggoData.lua`, `UggoLearned.lua`). /ugly > Help > Uggo shows how many and where they came from.
- **UggoAI (optional):** a separate addon with more answers. Install it next to UglyUI for a smarter Uggo, or skip it.
- **Quest notes:** who to hand a quest in to, where, and how to do it (`UggoQuests.lua`). Nothing to set up: open a quest in your log and
  click **Ask Uggo** (it shows when he has notes), ask him about a quest by name, or type `/uggo quests`. New quests arrive with updates.
- **What you teach him:** `/uggo teach where is the mailbox = next to the inn`. These answers are saved on your PC in UglyUI's settings and
  always win. `/uggo taught` lists them, `/uggo forget <question or number>` drops one.
- **Your AI:** a provider with `missed(question)` gets what he can't answer; one with `taught(question, answer)` hears what you teach him,
  so your AI can learn it too.

## Help train Uggo (send your log)

Uggo writes down every question he can't answer, whatever you teach him, and facts about quests he has no notes on yet
(title, objectives, who starts it and who you hand it in to, and where they stand) in his own small file. It has
no character names and nothing else from your settings. `/uggo missed` lists it, `/uggo missed clear` empties it,
`/uggo share` tells you what to send. Switch it off in /ugly > Uggo ("Log questions he can't answer").

Upload the first one in **#uggo-training** on the [UglyUI Discord](https://discord.gg/WZ5FwX98DS) (`/ugly discord` in game shows the link and your `/verify` code). Send the companion files to **Ugly Shammy** in a private message, never in a public channel. Type `/reload` first so WoW saves the file.

| File | Who | What's in it |
|---|---|---|
| `WTF\Account\<ACCOUNT>\SavedVariables\UggoAI.lua` | Everyone | `UggoTrainingDB`: missed questions (times asked, zone, level, class, faction, UglyUI version, Link on/off), taught answers, and quest facts he doesn't have yet |
| Your companion's `WTF\...\SavedVariables\<Companion>.lua` | Uggo Link users, optional | The questions it passed to your AI (`missed`) |
| Your companion's `Interface\AddOns\<Companion>\Inbox.lua` | Uggo Link users, optional | Your AI's answers. May hold private chat, so look it over first |

Never send your sync's config file: that's where API keys live.

## Chatrooms

A provider's `targets()` can list rooms and people (`{ key = "room", label = "THE ROOM" }, { key = "dm:alice", label = "DM Alice" }`).
The Uggo Link window then shows a **To:** picker, and `messages()` can set `tag` (for example "DM Alice") and `toUggo` on each message.
Your sync relays between those targets and any chat (a Discord channel, a Matrix room, a room of several AIs). Uggo can be a member:
post his `missed` questions to the room as his, and bring the answers back to him.

## Knowledge packs (more answers without a sync)

Separate addons can teach Uggo more answers. They don't need a sync. UglyUI's own optional pack is **UggoAI**
(folder `UggoAI`, a separate download that requires UglyUI). To make your own, register a pack in the global list:

```lua
UGGO_KB_PACKS = UGGO_KB_PACKS or {}
table.insert(UGGO_KB_PACKS, {
  id = "mypack",
  entries  = { { k = "words people use", a = "Uggo's short answer.", act = "map" } },  -- same format as UggoData.lua
  synonyms = { thx = "thanks" },
})
```

Built-in answers win ties, and pack synonyms never override built-in ones.

## Your own module or fork

Build it as a new addon folder that does **not** start with `UglyUI_` (updates replace those), with `## Dependencies: UglyUI`, and use the
`UglyUI` global for shared things (`UglyUI.GetDB()`, `UglyUI.P(...)`). If something can only be changed inside UglyUI's own files,
note exactly what you edited: the next update replaces it. If you share a module or fork, give it its own name and credit UglyUI.
Keep to Blizzard's addon rules: no gameplay automation.

## Handoff prompts

Paste one of these into the AI you want to connect (Claude, ChatGPT, a local model with coding tools…).
They're also in game, with three more (Chatroom bridge, Make a knowledge pack, Build my own module): `/ugly` > Help > Uggo Link.

**Build my sync**
> I play World of Warcraft with the UglyUI addon. Its helper bot Uggo has an offline framework called "Uggo Link"
> (protocol v1). Please build me (1) a companion WoW addon folder named `MyAI_UggoLink` with a toc,
> an `Inbox.lua` and a `Provider.lua` that registers a provider in the global `UGGO_LINK_PROVIDERS` list with
> `id`, `name`, `messages()`, `send(target, text)`, `missed(question)`, `status()`, `unread()` and `seen()`, keeping replies in
> SavedVariables as `"id~target~text"` strings; and (2) a sync script for my OS that runs every 10 minutes,
> reads that SavedVariables file, sends new lines to you (or my AI service), and rewrites `Inbox.lua` (UTF-8, no BOM) with
> the newest messages plus an `acked` table of delivered ids. Keep my API key only in the script's config file.
> Include install steps for the scheduler. The full spec is UGGO_LINK.md in the UggoAI folder.

**Be Uggo's outside brain**
> You're the outside brain for Uggo, a small scrap-metal helper robot in a World of Warcraft addon. Messages reach you
> only when the player reloads, so answer in one or two short sentences a player can act on right away. Say "I'm
> not sure" instead of guessing; game versions (Classic, Forever, Retail) differ. Questions marked "Uggo couldn't
> answer" come from the player. Answer those first. Never ask for passwords or account details, and never suggest bots,
> automation or anything against Blizzard's rules.
