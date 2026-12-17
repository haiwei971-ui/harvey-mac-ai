# Harvey Mac AI

[简体中文](../README.md) · [Builds](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml) · [Roadmap](Project.md)

Ask a model from the macOS menu bar. Choose DeepSeek, Ollama or LM Studio, or enter an HTTPS base URL for a service that supports OpenAI Chat Completions. The menu works independently of Apple Intelligence. You can also invoke a local model through a named Siri shortcut. Siri's default answers stay unchanged.

## Mainland China Macs

Harvey provides an independent path to a model of your choice. It leaves the Apple Intelligence provider, Qwen extension and default Siri behavior unchanged.

Start with **DeepSeek**. Check `https://api.deepseek.com` and choose `deepseek-flash` or `deepseek-v4-pro`. For another compatible provider, choose **Custom API** and enter the HTTPS base URL and model. Use **Save key** on the Mac and choose **China Mac check**. Confirm the purchase region. One fixed Chinese question goes to the API and may incur a charge. The local report shows `expected-Chinese-term=yes` if the reply contains the expected term. The requested model ID cannot verify the provider’s internal routing. No local model installation is required. A real API account on a mainland China Mac still needs testing.

For an optional local comparison, run `ollama pull gemma3:1b` with Ollama running. In the menu select Ollama, then choose **China Mac** on a Mac purchased in mainland China. Confirm the purchase region yourself. The check requires a running macOS 27.3 or newer system, a fixed Chinese answer term, and the expected resident Gemma 3 model family and digest. It does not verify Siri or identify the device by serial number. Select any supported model for ordinary questions.

## Set up a custom API

The settings and chat window opens at launch. Under **Custom API**, **Use OpenAI** fills in `https://api.openai.com/v1` and `gpt-5.4-mini` without sending a request. You can edit both fields. Paste your API key in **New API key**, then choose **Save key**.

Switch to another app to copy a value. The same window retains your entries. Close it with the red button or ⌘W to clear the unsaved key and conversation. Reopen from the Dock, the menu bar bubble or Applications. With Harvey active, ⌘1 also shows the main window. The draft URL and model stay available until you quit. Use ⌘Q or Quit in the Dock menu to exit, even when no windows are visible.

## Build from source

The app targets macOS 27.3 and later. Use full Xcode with the macOS 27.3 SDK or newer. The Xcode build packages the App Intents metadata and localizations.

```bash
git clone https://github.com/haiwei971-ui/harvey-mac-ai.git
cd harvey-mac-ai
swift test
bash scripts/build-app.sh
open "dist/Harvey Mac AI.app"
```

Open the speech bubble in your menu bar. Start a local model server and enter its exact model ID. Ollama uses port 11434 and LM Studio uses 1234. For Custom API, supply the HTTPS base URL including any API version path and save your bearer token to Keychain. The app appends `/chat/completions`. For local models, choose **Check Mac** to request a fixed Chinese reply. The report contains no prompt, answer or model ID. `han=yes` confirms Han characters were present. For remote models, **Test** sends a short fixed prompt, which may incur a charge.

## Process a selection

Place the app in Applications and launch it. Select text in a Services-compatible app, then choose **Services → Harvey Mac AI → Translate, Polish or Summarize**. Alternatively, open **Text Tools** from the menu bar and paste or enter your own text. Check the text, local model and output language. Click **Process locally**, review the result, then choose **Copy result**. The original document stays unchanged. Each window defaults to a local provider. For an API, explicitly choose DeepSeek or Custom API and click **Send remotely…**. Check the address and model, then confirm **Send once**.

Translation and summaries support English and Simplified Chinese. Polishing keeps the original languages. Changing the selection or closing the window drops the pending result. Text Tools never imports the menu conversation.

## Ask follow-up questions

Select a model and turn on **Remember turns** before typing. Up to four completed exchanges stay in memory, with a 32 KiB history budget and a combined 64 KiB input limit. The oldest full pairs drop first. A remote service receives the retained context along with the next question. Changing the server, address, model or stored credential clears history and turns the option off. The same happens on **Clear** or after ten minutes of inactivity. Toggling the option resets the current input and reply. Shortcuts, diagnostics and the CLI stay single-turn.

## Set up a voice shortcut

**DeepSeek or Custom API**. Move the app to Applications first. Verify the address and model and confirm **Bind & copy**. Use **Ask for Input**, **Run Shell Script** with the copied command and stdin, and **Show Result**. Test manually before invoking the named shortcut through Siri. The command uses a per-binding fingerprint and a Keychain credential. Keep it private. Running it can incur charges. Rebinding, **Unlink API** or changing the bound key in the app invalidates the previous command.

**Local models**

1. Move the app to Applications, open it, select a local model, and choose **Check Mac**. Click **Set for Siri**. The Siri row shows the saved destination. Changing the menu model or selecting Remote leaves it unchanged. **Unlink** clears it.
2. For the ad hoc build, click **Copy command**. In Shortcuts, add **Ask for Input**, **Run Shell Script**, and **Show Result**. Paste the copied command and pass the input via stdin. Move the app before copying its path.
3. To test the native **Ask Local Model** action without a shell, use a Mac with an existing Apple Development identity and run `HARVEY_TEAM_ID=YOURTEAMID bash scripts/build-app.sh` with your own team ID. The script verifies the team in the signature. Replace the shell action with **Ask Local Model** and supply the input as its **Question**. Signed execution still needs device verification.
4. Name the shortcut “Ask my model”, run it manually, then try Siri.

The action uses a 20-second network timeout. Warm up the model first if needed. The following commands read a single question from stdin. The first calls the same intent handler directly, bypassing system discovery. The second keeps the previous explicit model selection. Use `lm-studio` for LM Studio.

```bash
app="/Applications/Harvey Mac AI.app/Contents/MacOS/HarveyMacAI"
printf '%s' 'What is a unit test?' | "$app" --shortcut
printf '%s' 'What is a unit test?' | "$app" --ask ollama 'YOUR_MODEL_ID'
```

## What the preview covers

By default the menu sends one question. A network error stops the request. Harvey never switches providers automatically. A server on your Mac may still forward requests, and Siri may use Apple services. Check [data handling](../SECURITY.md) before using sensitive text.

The ad hoc build lacks a signing team. A previous test showed the action in Shortcuts, but the system could not connect to the app. Native invocation, real LM Studio and hands-free Siri on mainland China Macs running macOS 27.3 or later still need [device testing](https://github.com/haiwei971-ui/harvey-mac-ai/issues/1).

The arm64 artifact labeled `build-only` has passed compilation and bundle checks. Separate core tests run on the host without launching the app. The `preview` label additionally requires a compatible host to launch the app and run live Ollama inference. Neither artifact is Developer ID signed or notarized. If macOS blocks it, keep system protections enabled and build from source.
