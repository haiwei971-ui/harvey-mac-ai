import Foundation
import HarveyCore

func ui(_ en: String, _ zh: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? zh : en
}

func explain(_ error: Error) -> String {
    if error is APIShortcut.Failure {
        return ui("This API command is inactive. Bind a new one in Harvey Mac AI.",
                  "API 命令未绑定或已失效。请在 Harvey Mac AI 中重新绑定并复制。")
    }
    if let failure = error as? DeviceProbe.Failure {
        switch failure {
        case .unsupportedSystem: return ui("Requires macOS 27.3 or later.", "需要 macOS 27.3 或更高版本。")
        case .unconfirmedDevice: return ui("Purchase region unconfirmed.", "尚未确认购买地区。")
        case .modelMismatch: return ui("Check the installed gemma3:1b revision in Ollama.",
                                       "请核对 Ollama 中 gemma3:1b 的模型版本。")
        case .unexpectedReply: return ui("Model replied without the expected Chinese term.",
                                         "收到回复，但未检测到预期中文词。")
        }
    }
    if let failure = error as? ShortcutFailure { return failure.message }
    if error is CancellationError { return ui("Cancelled.", "已取消。") }
    if let issue = error as? Keychain.Problem {
        switch issue {
        case .missing: return ui("Save an API key for this URL first.", "请先为此地址保存 API 密钥。")
        case .access: return ui("Check Keychain access.", "请检查钥匙串访问权限。")
        }
    }
    guard let issue = error as? HarveyError else {
        return ui("The request could not finish.", "请求未完成。")
    }
    switch issue {
    case .missingModel: return ui("Enter a model ID.", "请填写模型标识。")
    case .badEndpoint: return ui("Enter an HTTPS base URL without secrets or query parameters.",
                                 "请填写 HTTPS 基础地址，不含密钥或查询参数。")
    case .badPrompt: return ui("Enter 1–65,536 bytes of text.", "请输入 1 至 65,536 字节的文本。")
    case .cloudModel: return ui("Choose a downloaded Ollama model.", "请选择已下载的 Ollama 模型。")
    case .invalidKey: return ui("Check the API key format.", "请检查 API 密钥格式。")
    case .noShortcut: return ui("Choose a local model in Harvey Mac AI and click Set for Siri.",
                                "请在 Harvey Mac AI 中选择本机模型，点击「设为 Siri 模型」。")
    case .timedOut: return ui("Request timed out. Load the model first or try a shorter question.",
                              "请求超时。请先加载模型，或缩短问题后重试。")
    case .network: return ui("Check the model server and connection.", "请检查模型服务和网络连接。")
    case .redirect: return ui("Redirect blocked. Check the base URL.", "已阻止重定向，请检查基础地址。")
    case .malformed: return ui("No readable text in the answer.", "返回结果没有可读文本。")
    case .tooLarge: return ui("Response exceeds 2 MiB.", "响应超过 2 MiB。")
    case .http(401): return ui("HTTP 401 · Check your API key.", "HTTP 401 · 请核对 API 密钥。")
    case .http(402): return ui("HTTP 402 · Check your balance.", "HTTP 402 · 请检查账户余额。")
    case .http(429): return ui("HTTP 429 · Rate limited. Try later.", "HTTP 429 · 请求过于频繁，请稍后再试。")
    case .http(let status): return ui("Server returned HTTP \(status).", "服务返回 HTTP \(status)。")
    }
}
