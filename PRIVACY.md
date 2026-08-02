# Privacy

Quantux is a local-first personal macOS application.

## Data stored locally

- The DeepSeek API key is stored in macOS Keychain and is accessible only while the user session is unlocked.
- Pet settings, interaction counts, recent chat messages, and manually pinned memories are stored under the current user's Application Support directory.
- The state directory and state file are created with user-only filesystem permissions where supported.

## Data sent to DeepSeek

Quantux contacts `api.deepseek.com` only when the user tests an API key or actively sends a chat message. A request may contain:

- the current message;
- up to 12 recent messages, normally about six conversational rounds;
- up to eight memories explicitly pinned by the user;
- the configured pet nickname.

Search-like requests may ask DeepSeek to use its server-side search capability and may incur additional API charges. Quantux does not operate a proxy server and does not receive the user's API key or conversation data through a developer-controlled service.

## Accessibility permission

When enabled, Accessibility is used only to read the front application's window role, position, size, and minimized state. Quantux does not read window titles, screen pixels, clipboard contents, keyboard input, or files through this permission.

## Deletion

The API key can be deleted from Settings. Conversation history and pinned memories can also be cleared from Settings. Removing the app does not automatically remove its Application Support data or Keychain item.
