# Data handling and security

Harvey Mac AI is a development preview. Use synthetic input for testing.

| Data | Where it goes |
| --- | --- |
| Question | The displayed destination receives only the current question by default. Enabling **Remember turns** also sends the retained context to that destination. |
| Selected text | macOS supplies the text through the Services pasteboard. The app neither polls the clipboard nor captures the screen. Each window starts with a loopback model. **Process locally** submits only the instruction and edited text to that model. Choosing a remote provider requires an explicit **Send once** confirmation with the destination and model before using its Keychain entry. **Copy result** writes the preview to the general pasteboard. |
| Conversation | The menu keeps up to four completed turns in memory for one backend, normalized base URL and model. The history limit is 32 KiB and the input limit including history is 64 KiB. |
| Test prompt | A fixed short string sent to the selected model. The question field is excluded. |
| Local check | The fixed diagnostic prompt goes to the selected loopback server. The report shows OS version, process architecture, UI language, backend type, elapsed time and text detection flags. It is not uploaded. |
| API check on a mainland China Mac | The operator confirms the purchase region locally. Only a fixed Chinese prompt goes to the API along with the model ID and authorization. The report contains the running OS version, preset route and requested preset ID or a generic custom route, and test flags. No custom URL or model name, prompt, answer or device ID is included. |
| Gemma 3 comparison | Requires an operator-confirmed purchase region and a compatible running OS. It uses the fixed Gemma 3 reference model and queries the local Ollama resident model list. It returns only the OS version, the confirmation flag, the fixed model and digest prefix, and test flags. No serial number, full model inventory, question or reply enters the report. |
| Siri selection | **Set for Siri** stores a separate local provider and model ID in user preferences. The action accepts one question and no address or credentials. **Unlink** clears this selection. Existing scripts with explicit model arguments still work. |
| Answer | Plain text in the menu panel, the App Intent result and dialog, or command output. Subsequent shortcut actions can read the result. |
| API key | The remote mode uses a non-synchronizing Keychain item scoped to the normalized HTTPS base URL, including its path. The local App Intent, `--shortcut`, `--ask` and `--check` never access it. Only an explicitly bound `--ask-api` command can use it from the CLI. |
| Settings | The selected tab, model names, last saved custom API base URL and API shortcut display label are stored in user preferences. Keep secrets out of these fields. |

**Copy command** writes the quoted application path and `--shortcut` to the general pasteboard. The command excludes the question, model name, answer and credentials. Recopy the command if the app moves.

**Bind & copy** is a separate opt-in for remote shortcuts. A confirmed binding stores the canonical HTTPS base, model and a random nonce in a separate Keychain item. The copied command contains the executable path, `--ask-api` and a binding fingerprint. It contains no API key. Anyone able to run the command under your Mac account can send a prompt to that provider at your expense. Keep the command private, including from clipboard sync and untrusted shortcuts. Rebinding invalidates earlier commands. **Unlink API** disables subsequent invocations. Saving or deleting the bound credential in the app also removes the binding. The app checks the saved destination and fingerprint before accessing the API key. Menu edits alone never redirect an existing command.

The app has no analytics client or conversation database. Questions and answers can remain in the panel until cleared. Use **Clear** after a session. The app uses ephemeral URL sessions, rejects HTTP redirects, limits inputs to 64 KiB and responses to 2 MiB, and does not display raw provider errors. A cancelled request may already have reached the provider.

## Editing a key

The configuration window stays open when the app loses focus. Its masked key field keeps unsaved input in memory until you close the window, change the provider or configured destination, save or remove the key, or quit. No key is saved by switching apps or selecting a preset. The form does not read a stored key back into the field. Closing the window keeps unfinished custom address and model edits in memory until quit. Previously saved Keychain items remain separate.

## Conversation lifetime

Changing the service, address or model, saving or deleting a key in the app, toggling memory or choosing **Clear** resets the conversation. History expires after ten idle minutes. The next request checks the expiry even if the Mac was asleep. A new destination never inherits or restores the old context. Failed and cancelled requests do not create turns. The app never attaches this context to Text Tools, CLI, Siri or diagnostic requests.

The preview window can display sensitive text until closed or replaced. Only use trusted model servers. Review model output before using it. A copied result may be visible to other apps or clipboard sync services.

## Local boundary

Local mode targets `127.0.0.1` on port 11434 or 1234. Harvey does not verify the identity of the process that owns that port. Check your model server before submitting data. The app rejects common Ollama cloud aliases, but an address on your Mac does not prove inference stays on your Mac. Use a downloaded model and check the server's routing, retention and cloud settings. The App Intent limits the network request to 20 seconds. Switching to a remote provider in the menu does not change an existing Siri selection. Siri and dictation have [separate privacy controls](https://www.apple.com.cn/legal/privacy/data/zh-cn/ask-siri-dictation/).

## Remote boundary

Only use an endpoint you trust. The remote service receives the prompt, model identifier and bearer token. Changing the base URL selects a different Keychain item. To delete an old key, enter its previous base URL and choose **Remove key**. Removing the app does not remove Keychain items. If a key is exposed, revoke it at the provider.

## Reporting

For a non-sensitive bug report, include the app commit, OS version, backend type and a minimal fictional example. Do not post tokens, real prompts, personal documents, account identifiers, network captures or unredacted logs. For a sensitive finding, use GitHub's private vulnerability reporting option if the repository offers it. Otherwise open a minimal issue requesting a private contact channel without publishing sensitive details.
