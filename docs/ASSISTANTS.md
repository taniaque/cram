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

## Turning it on
Settings > Assistants. **Set up Claude** makes a small `.mcpb` file and opens it, and Claude shows its own installation window. Other assistants get the command to copy: the path of Cram and `--assistant`.

## In what order
1. The connection, the mailbox and `find_people` (done).
2. `add_person`, `write_note`, `set_follow_up`, and the list of what assistants changed, with undo.
3. Settings, the owner's yes, setting up Claude, private people.
4. Pictures: the service, `suggest_picture`, and the window to choose.
5. Later, after the owner has used it: the other two levels.
