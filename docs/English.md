# Harvey Mac AI

[简体中文](../README.md) · [Builds](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml) · [Roadmap](Project.md)

Ask a model from the macOS menu bar. Pick Ollama or LM Studio on your Mac, or enter an HTTPS base URL for a service that supports OpenAI Chat Completions. The menu works independently of Apple Intelligence. You can also invoke a local model through a named Siri shortcut. Siri's default answers stay unchanged.

## Build from source

The app targets macOS 13 and later. Build on a Mac with full Xcode 16 or later selected. The Xcode build packages the App Intents metadata and localizations.

```bash
git clone https://github.com/haiwei971-ui/harvey-mac-ai.git
cd harvey-mac-ai
swift test
bash scripts/build-app.sh
open "dist/Harvey Mac AI.app"
```

Open the speech bubble in your menu bar. Start a local model server and enter its exact model ID. Ollama uses port 11434 and LM Studio uses 1234. For Remote, supply the HTTPS base URL including any API version path and save your bearer token to Keychain. The app appends `/chat/completions`. For local models, choose **Check Mac** to request a fixed Chinese reply. The report contains no prompt, answer or model ID. `han=yes` confirms Han characters were present. For remote models, **Test** sends a short fixed prompt, which may incur a charge.

## Set up a voice shortcut

1. Move the app to Applications, open it, select a local model, and choose **Check Mac**. Click **Set for Siri**. The Siri row shows the saved destination. Changing the menu model or selecting Remote leaves it unchanged. **Unlink** clears it.
2. In Shortcuts, search for **Ask Local Model** under Harvey Mac AI. Enter a question, add **Show Result**, then run the shortcut.
3. Try “Ask Harvey Mac AI” with Siri. To use your own phrase, name the shortcut “Ask my model”. Place **Ask for Input** first, feed its text into **Question**, then use **Show Result** or **Speak Text** on the answer.

The action uses a 20-second network timeout. Warm up the model first if needed. The following commands read a single question from stdin. The first calls the same intent handler directly, bypassing system discovery. The second keeps the previous explicit model selection. Use `lm-studio` for LM Studio.

```bash
app="/Applications/Harvey Mac AI.app/Contents/MacOS/HarveyMacAI"
printf '%s' 'What is a unit test?' | "$app" --shortcut
printf '%s' 'What is a unit test?' | "$app" --ask ollama 'YOUR_MODEL_ID'
```

## What the preview covers

Each request contains one question. A network error stops the request. Harvey never switches providers automatically. A server on your Mac may still forward requests, and Siri may use Apple services. Check [data handling](../SECURITY.md) before using sensitive text.

An Apple silicon CI Mac has run real Ollama inference with Qwen2.5 0.5B, a server shutdown test and a Keychain isolation check. LM Studio uses a mock server. Real LM Studio, Keychain permission dialogs and hands-free interactions on mainland China Macs still need [device testing](https://github.com/haiwei971-ui/harvey-mac-ai/issues/1). The temporary Apple silicon build in Actions is ad hoc signed and has no Developer ID signature or notarization. Build from source if macOS blocks a downloaded preview.
