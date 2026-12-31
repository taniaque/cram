# Assistants

How an assistant such as Claude works with Cram over the Model Context Protocol (MCP). The owner asked for this on 31 December 2026. It is off until they turn it on.

## What the owner agreed to
- Three levels. **Add only** is the first and the only one being built now: an assistant finds people by name, adds people, writes notes, sets follow-ups and suggests pictures. It never sees a note, promise, birthday, email address or phone number. **Add and read** and **Add, read and edit** come later.
- Each assistant needs the owner's yes once, and can be removed at any time.
- People marked private stay hidden from assistants.
- Nobody is ever deleted by an assistant.
- The owner sees what an assistant changed and can undo it.
- Finding pictures and adding them as profile pictures is a main use.

## How it works
    Claude  --lines of JSON-->  Cram --assistant  --files in Cram's own folder-->  Cram
- The assistant starts a second copy of Cram with `--assistant` (`AssistantBridge`). It has no window. It speaks MCP on standard input and output, in the version of July 2026 and in the older ones that begin with `initialize` (`AssistantConversation`).
- It is the same program with the same signature, so macOS gives it Cram's own folder and nothing else. It passes each request on through `AssistantMailbox`, opens Cram if needed, and waits for the answer.
- Only the Cram the owner uses reads or changes the library (`AssistantService`, `AssistantDesk`). So there is one writer, and every change goes through the same undo, checks and saving as the owner's own.
- An assistant gives itself its name, and nobody can check that. The owner's yes protects against surprises, not against harmful software that already runs on the Mac.
- `scripts/check-assistant.sh` speaks with the finished app on every Mac build, both ways, with assistants off, not allowed and allowed.

## Pictures
- Cram has no right to use the internet and keeps it that way. Pictures come through a separate small service inside the app, `CramPictures`, which may go online but has no access to Cram's folder. It gets one address, and gives back one small square picture.
- Only `https`, only public addresses, only pictures, 10 MB at most, no cookies, and every redirect is checked again.
- LinkedIn is refused. It forbids copying profiles by software and restricts accounts for it.
- A picture is only a suggestion. The owner sees all of them together, next to the names and the site each came from, and chooses. Nobody's present picture is replaced without a choice.

## The tools
| Tool | What it does | Limits |
| --- | --- | --- |
| `find_people` | id, name, role, organisation, group, and whether there is a picture, 25 at a time | private people are not there at all |
| `add_person` | adds somebody, with contact details if the assistant has them | the same name is refused once, until the assistant says it is another person |
| `write_note` | writes into the history, also for an earlier day | dates in the words are not read as a follow-up |
| `set_follow_up` | sets the day | from today to five years ahead |
| `suggest_picture` | gives the address of a picture | one waiting picture for each person, 200 in all; a refused one is not taken again |

After 100 changes the owner has not looked at, Cram takes no more until they have. An answer never holds a note, promise, birthday, email address, phone number or LinkedIn address, and neither does an error.

## What the owner sees
- **Settings > Assistants**: a switch, off at first. **Set up Claude** opens `Cram.mcpb`, a small file inside the app, and Claude shows its own installation window. The file starts `/Applications/Cram.app/Contents/MacOS/Cram --assistant`, so Cram must stand in Applications. The official packaging tool accepts it with `"type": "binary"` and that path as `mcp_config.command`. Other assistants get the command to copy. Below stand the allowed assistants, each with **Remove**.
- **The first call of a new assistant** makes the Dock icon jump and shows a question in Cram. Cram never comes to the front by itself, and Return does not choose **Allow**.
- **From assistants**, a sheet: first the waiting pictures, all at once. The owner takes the wrong ones out with **Not them**, and one button uses the rest. Then everything that was added, each with **Take back**. A plain line at the bottom of the sidebar leads there while there is something new.
- An assistant's change can also be undone with Command-Z, like the owner's own.
- What assistants did stands in `Application Support/Cram/assistants.json`, as ids and dates without the words of any note. It is not part of the library or the backup.
- **Hide from assistants** in the menus of a person. This is a new field, so it raises the version of the stored files.

## In what order
1. The connection, the mailbox and `find_people`; the picture helper, tried with `--picture ADDRESS`, an argument that goes away with step 4.
2. Logic, two pieces that can be written side by side: the tools that add with the list of changes, and the waiting pictures.
3. Logic: hidden people.
4. The interface: the switch, the question, **From assistants**, the sidebar line, `Cram.mcpb`.
5. Later, after the owner has used it: the other two levels.
