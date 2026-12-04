"""Check source rules that the Swift compiler cannot enforce."""
import plistlib
import re
from pathlib import Path
from tempfile import TemporaryDirectory


PUBLIC_SCRIPT = re.compile(r"(?<![\w\"'])`?(?:evaluateJavaScript|callAsyncJavaScript)\b")
COMMENT = re.compile(r"/\*.*?\*/|//[^\n]*", re.S)
IOS_BROWSER_ENTITLEMENT = "com.apple.developer.web-browser"
ENGINE_IMPORT = re.compile(r"^\s*(?:@\w+\s+)*import\s+(?:WebKit|CobbleChromium\w*|Chromium\w*)\b", re.M)


def violations(root):
    for directory in ("App", "Browser", "Domain", "Engine", "Persistence", "UI"):
        for path in sorted((root / directory).rglob("*.swift")):
            source = COMMENT.sub(lambda m: "\n" * m.group().count("\n"), path.read_text(encoding="utf-8"))
            for match in PUBLIC_SCRIPT.finditer(source):
                line = source.count("\n", 0, match.start()) + 1
                yield f"{path.relative_to(root)}:{line}: use callWithoutUserGesture for WebKit page scripts"
    for directory in ("Browser", "Domain", "Persistence", "UI"):
        for path in sorted((root / directory).rglob("*.swift")):
            for match in ENGINE_IMPORT.finditer(path.read_text(encoding="utf-8")):
                yield f"{path.relative_to(root)}: rendering engines stay in Engine/ adapters ({match.group().strip()})"
    with (root / "Cobble.entitlements").open("rb") as file:
        if IOS_BROWSER_ENTITLEMENT in plistlib.load(file):
            yield f"Cobble.entitlements: remove iOS-only entitlement {IOS_BROWSER_ENTITLEMENT}"


def test_violations():
    with TemporaryDirectory() as directory:
        root = Path(directory)
        (root / "Engine").mkdir()
        (root / "Engine" / "Page.swift").write_text(
            'view.evaluateJavaScript("1")\n'
            'let call = view?.\n    callAsyncJavaScript\n'
            'WebKitPageAutomation.callWithoutUserGesture(view, body: body, arguments: [:])\n'
            'let selector = "_evaluateJavaScript:withArguments:"\n'
            '// Never call webView.evaluateJavaScript here.\n'
            'evaluateJavaScript("2")\n',
            encoding="utf-8",
        )
        (root / "Domain").mkdir()
        (root / "Domain" / "Tab.swift").write_text("import Foundation\n@preconcurrency import WebKit\n", encoding="utf-8")
        path = root / "Cobble.entitlements"
        path.write_bytes(plistlib.dumps({IOS_BROWSER_ENTITLEMENT: True}))
        assert list(violations(root)) == [
            "Engine/Page.swift:1: use callWithoutUserGesture for WebKit page scripts",
            "Engine/Page.swift:3: use callWithoutUserGesture for WebKit page scripts",
            "Engine/Page.swift:7: use callWithoutUserGesture for WebKit page scripts",
            "Domain/Tab.swift: rendering engines stay in Engine/ adapters (@preconcurrency import WebKit)",
            f"Cobble.entitlements: remove iOS-only entitlement {IOS_BROWSER_ENTITLEMENT}",
        ]


if __name__ == "__main__":
    test_violations()
    failures = list(violations(Path(__file__).resolve().parents[1]))
    if failures:
        raise SystemExit("\n".join(failures))
    print("PASS: engine boundary, WebKit page script and browser entitlement source checks")
