"""Prepare an isolated, checksum-locked subset. Never run upstream build scripts."""
import hashlib
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MANIFEST = json.loads((HERE / "upstream.json").read_text())
AI = "Vendor/enableMacosAI/"
PARTS = {
    "InstallSH": "install.sh", "LoaderSH": "region-kext-load.sh",
    "Plist": "com.local.regionkext.plist", "PCCSH": "pcc-diagnose.sh",
    "KextBin": "RegionSpoof.kext/Contents/MacOS/RegionSpoof",
    "KextPlist": "RegionSpoof.kext/Contents/Info.plist",
    "KextCodeRes": "RegionSpoof.kext/Contents/_CodeSignature/CodeResources",
}

def digest(data):
    return hashlib.sha256(data).hexdigest()


def checked(base, name):
    path = base / name
    if path.resolve() != path or not path.is_file():
        raise ValueError("Unsafe component path " + name)
    data = path.read_bytes()
    if digest(data) != MANIFEST["files"][name]:
        raise ValueError("Component mismatch " + name)
    return data


def cut(text, left, right, replacement=""):
    start = text.index(left)
    end = text.index(right, start + len(left))
    return text[:start] + replacement + text[end:]


def narrow_installer(script):
    # Restrict the vendor installer to new installs, explicit refresh and rollback.
    # The receipt belongs to root. No defaults from the UI confer ownership.
    script = script.replace("set -uo pipefail", """# Modified by Harvey Siri Lab 2026-12-18. See NOTICE.txt.
set -uo pipefail
[ "$EUID" = 0 ] || exit 77
umask 022
""")
    script = cut(script, "strip_quarantine(){", "install_daemon(){")
    script = script.replace("  strip_quarantine\n", "")
    script = cut(script, '  [ -f "$LEGACY_LOADER_DST" ]', '  cp "$PLIST_SRC"')
    script = script.replace('rm -f "$PLIST_DST" "$LOADER_DST" "$LEGACY_LOADER_DST"',
                            'rm -f "$PLIST_DST" "$LOADER_DST" || die "清理失败"')
    script = cut(script, '  if [ "$pmaj" -lt 15 ]', '  ok "Apple Silicon', '''  if [ "$pmaj" -lt 27 ] || { [ "$pmaj" -eq 27 ] && [ "$pmin" -lt 3 ]; }; then
    die "需要 macOS 27.3 或以上"
  fi
''')
    script = cut(script, '  local rc; rc="$(region_code)"', '  case "$(kext_policy_state)"', '''
  sip_fully_off && die "不接受 SIP 全部关闭的环境"
  sip_allows_kext || die "当前 SIP 配置仍强制 kext 签名"
''')
    script = cut(script, "  if sip_fully_off; then", "do_install(){", '''
  if amfi_bypass_bootarg; then die "启动参数异常，拒绝改写"; fi
}
''')
    script = cut(script, '  hr; info "复制文件到系统目录"', "  install_daemon\n", '''
  local out upgraded=0 refresh_rc=0 item
  for item in "$KEXT_DST" "$PLIST_DST" "$LOADER_DIR" "$LEGACY_LOADER_DST" "$receipt"; do
    [ ! -e "$item" ] && [ ! -L "$item" ] || die "检测到现有安装，停止"
  done
  if kext_loaded || launchctl print "$DAEMON" >/dev/null 2>&1; then die "已有组件"; fi
  mkdir -m 755 "$receipt" || die "无法保留安装凭据"
  cp -R "$KEXT_SRC" "$KEXT_DST" || die "复制失败"
  chown -R 0:0 "$KEXT_DST" || die "属主异常"
''')
    script = script.replace('  rm -rf "$KEXT_DST"\n', '''  rm -rf "$KEXT_DST" || die "清理扩展失败"
  [ ! -e "$KEXT_DST" ] && [ ! -e "$PLIST_DST" ] && [ ! -e "$LOADER_DST" ] || die "仍有残留"
  rmdir "$receipt" || die "清理凭据失败"
''')
    script = script[:script.index("do_diagnose(){")] + '''
receipt="/private/var/db/io.github.haiwei971.harvey-siri-lab.region-v1"
for parent in /Library /Library/Extensions /Library/LaunchDaemons "/Library/Application Support" /private/var/db; do
  [ -d "$parent" ] && [ ! -L "$parent" ] && [ "$(stat -f %u "$parent")" = 0 ] || die "系统目录异常"
done
case "${1:-install}" in
  install) do_install ;;
  refresh|uninstall)
    [ -d "$receipt" ] && [ ! -L "$receipt" ] && [ "$(stat -f %u "$receipt")" = 0 ] || die "未找到本工具的安装凭据"
    for item in "$KEXT_DST" "$LOADER_DIR" "$PLIST_DST" "$LOADER_DST"; do
      [ ! -L "$item" ] || die "拒绝符号链接"
    done
    if [ -e "$KEXT_DST" ]; then diff -qr "$KEXT_SRC" "$KEXT_DST" >/dev/null || die "扩展已被更改"; fi
    if [ -e "$LOADER_DST" ]; then cmp -s "$LOADER_SRC" "$LOADER_DST" || die "加载项不匹配"; fi
    if [ -e "$PLIST_DST" ]; then cmp -s "$PLIST_SRC" "$PLIST_DST" || die "配置不匹配"; fi
    if [ "$1" = uninstall ]; then do_uninstall; else do_refresh; fi ;;
  *) exit 64 ;;
esac
'''
    for deny in ("nvram -d", "nvram boot-args=", "csrutil disable", "xattr -d", "strip_quarantine"):
        if deny in script:
            raise ValueError("Unexpected operation " + deny)
    for need in ('mkdir -m 755 "$receipt"', 'rmdir "$receipt"', 'do_refresh(){', 'do_uninstall(){'):
        if script.count(need) != 1:
            raise ValueError("Incomplete restriction " + need)
    return script


def prepare(base, out):
    files = {path: checked(base.resolve(), path) for path in MANIFEST["files"]}
    out.mkdir()
    vendor = out / "enableMacosAI"
    for rel in [*PARTS.values(), "LICENSE", "NOTICE.txt"]:
        dst = vendor / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(files[AI + rel])
    installer = vendor / "install.sh"
    installer.write_text(narrow_installer(installer.read_text()))
    with (vendor / "NOTICE.txt").open("a") as f:
        f.write("\nModified install.sh by Harvey Siri Lab 2026-12-18. Restricted to macOS 27.3+, "
                "fresh installation and owned rollback. Removed boot-argument changes, quarantine "
                "manipulation, old-install cleanup and diagnostic entry points. Kernel binary unchanged.\n")
    (out / "MacOverseas-LICENSE").write_bytes(files["LICENSE"])
    engine = files["Sources/BuiltInEngines.swift"].decode().split("// MARK: - Built-In Legacy")[0]
    # This product never changes AppleLocale. In particular an unrelated value
    # in preferences must never become a global write during recovery.
    engine = cut(engine, "enum BuiltInLocaleHelper", "enum BuiltInLocationPreset")
    engine = engine.replace("            BuiltInLocaleHelper.resetGeoServicesCaches()\n", "")
    engine = cut(engine, '            var localeNote = ""', "            return parseApplyOutput",
                 '            let localeNote = ""\n')
    engine = cut(engine, '            let hasLocationError =', "            return parseRestoreOutput",
                 '            let localeNote = ""\n')
    engine = engine.replace("if exitCode == 0 || log.contains", "if exitCode == 0 && log.contains")
    engine = engine.replace('if log.contains("requires a reboot") || log.contains("请【重启一次】") || log.contains("需要重启后才会加载")',
                            'if exitCode == 0 && (log.contains("requires a reboot") || log.contains("请【重启一次】") || log.contains("需要重启后才会加载"))')
    engine = cut(engine, '        if exitCode == 0 {', '        let cleaned = BuiltInLocationRunner.cleanOSAScriptError(log)')
    engine = engine.replace('if tokens.contains(where: { $0.hasPrefix("country_applied:") }) {',
                            'if tokens == ["applied", "country_applied:US"] {')
    engine = cut(engine, '        return .applied(detail: "已定位至\\(preset.displayName)\\(localeNote)。',
                 "    static func parseRestoreOutput", '        return .failed("未知定位结果")\n    }\n\n')
    engine = engine.replace('        if locNothing && !ccRestored', '        guard [["restored"], ["restored", "country_restored"], ["nothing"]].contains(tokens) else { return .failed("未知恢复结果") }\n        if locNothing && !ccRestored')
    engine = engine.replace("Mac外区伴侣需要管理员权限", "Harvey Siri Lab 需要管理员权限")
    engine = engine.replace("并清理地图缓存", "")
    engine = "".join(line for line in engine.splitlines(keepends=True) if "/usr/bin/xattr" not in line)
    if "CFPreferencesSetValue" in engine or "BuiltInLocaleHelper" in engine or "/etc/hosts" in engine or "killall" in engine or "xattr -d" in engine:
        raise ValueError("Unexpected engine capabilities")
    (out / "Engine.swift").write_text(engine)
    helper = files["Helper/LocationCore.swift"].decode()
    helper = helper.replace('"/var/db/mac-location-preferences-probe"', '"/var/db/io.github.haiwei971.harvey-siri-lab.location-v1"')
    # A missing system cache is not a successful restore. Never discard the only copy.
    helper = cut(helper, "        // If macOS removed or replaced", "        try backups.removeRaw(Self.backupName)",
                 '        guard store.exists() else { throw AppError("国家码缓存缺失，已保留备份") }\n'
                 '        try store.writeBytes(original, lock: false)\n'
                 '        guard try store.readBytes() == original, !store.isLocked() else { throw AppError("还原未核实，已保留备份") }\n')
    (out / "LocationCore.swift").write_text(helper)
    (out / "main.swift").write_bytes(files["Helper/main.swift"])
    print("PASS pinned MacOverseas sources and vendor assets", MANIFEST["commit"])


def pin(work, helper):
    data = helper.read_bytes()
    lines = [f'let expectedLocationHelperSize = {len(data)}',
             f'let expectedLocationHelperSHA256 = "{digest(data)}"']
    for name, rel in PARTS.items():
        sha = digest((work / "enableMacosAI" / rel).read_bytes())
        lines.append(f'let expectedEnableAI{name}SHA256 = "{sha}"')
    mask = {str(p.relative_to(work / "enableMacosAI")): digest(p.read_bytes())
            for p in sorted((work / "enableMacosAI").rglob("*")) if p.is_file()}
    lines.append("let labResourceDigests: [String: String] = [" + ", ".join(
        f'"{k}": "{v}"' for k, v in mask.items()) + "]")
    (work / "Pins.swift").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    op, a, b = sys.argv[1:]
    {"prepare": prepare, "pin": pin}[op](Path(a), Path(b))
