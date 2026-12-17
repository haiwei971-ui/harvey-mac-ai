# Harvey Mac AI

[简体中文](../README.md) · [Builds](https://github.com/haiwei971-ui/harvey-mac-ai/actions/workflows/macos.yml) · [Roadmap](Project.md)

Ask a model from the macOS menu bar. Pick Ollama or LM Studio on your Mac, or enter an HTTPS base URL for a service that supports OpenAI Chat Completions. The menu works independently of Apple Intelligence. You can also invoke a local model through a named Siri shortcut. Siri's default answers stay unchanged.

## Build from source

Use macOS 13 or later and a Swift 5.9 or newer toolchain.

```bash
git clone https://github.com/haiwei971-ui/harvey-mac-ai.git
cd harvey-mac-ai
swift test
bash scripts/build-app.sh
open "dist/Harvey Mac AI.app"
```

Open the speech bubble in your menu bar. Start a local model server and enter its exact model ID. Ollama uses port 11434 and LM Studio uses 1234. For Remote, supply the HTTPS base URL including any API version path and save your bearer token to Keychain. The app appends `/chat/completions`. For local models, choose **Check Mac** to request a fixed Chinese reply. The report contains no prompt, answer or model ID. `han=yes` confirms Han characters were present. For remote models, **Test** sends a short fixed prompt, which may incur a charge.

## Set up a voice shortcut

Move the built app to `~/Applications`. Create a shortcut named “Ask my model”. Add **Ask for Input** with the Text type, **Run Shell Script** with input passed to stdin, then **Show Result** or **Speak Text**. Use this script with your model ID. For LM Studio, replace `ollama` with `lm-studio`.

```bash
"$HOME/Applications/Harvey Mac AI.app/Contents/MacOS/HarveyMacAI" --ask ollama 'YOUR_MODEL_ID'
```

Keep the question on standard input. Never insert spoken text into the shell command. Test the shortcut manually, then ask Siri to run it by name. The CLI accepts only the two loopback destinations and does not use the menu's remote credentials.

## What the preview covers

Each request contains one question. A network error stops the request. Harvey never switches providers automatically. A server on your Mac may still forward requests, and Siri may use Apple services. Check [data handling](../SECURITY.md) before using sensitive text.

An Apple silicon CI Mac has run real Ollama inference with Qwen2.5 0.5B, a server shutdown test and a Keychain isolation check. LM Studio uses a mock server. Real LM Studio, Keychain permission dialogs and hands-free interactions on mainland China Macs still need [device testing](https://github.com/haiwei971-ui/harvey-mac-ai/issues/1). The temporary Apple silicon build in Actions is ad hoc signed and has no Developer ID signature or notarization. Build from source if macOS blocks a downloaded preview.
