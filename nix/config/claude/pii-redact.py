"""Redact personal data from text before it reaches a model.

Modes:
  pii-redact          filter stdin to stdout
  pii-redact --hook   Claude Code hook: PostToolUse rewrites tool output,
                      PreToolUse keeps failing Bash commands redactable
  pii-redact --tree   redact a JSON value from stdin, JSON to stdout

Each value becomes <kind:hash>. The hash is an HMAC under a per-machine key,
so equal values get equal placeholders and records stay correlatable.
"""

import hashlib
import hmac
import ipaddress
import json
import os
import re
import secrets
import sys
from pathlib import Path

KEY_PATH = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "pii-redact/key"

PLACEHOLDER = re.compile(r"<[a-z]+:[0-9a-f]{6}>")

SKIPPED_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit", "Glob", "LSP", "TodoWrite"}

# Read output of source files stays exact so edits keep matching the file.
SOURCE_EXTENSIONS = {
    ".c", ".cjs", ".cpp", ".cs", ".css", ".fish", ".go", ".h", ".hbs", ".html", ".java",
    ".js", ".jsx", ".kt", ".lua", ".md", ".mjs", ".mts", ".cts", ".nix", ".php", ".phtml",
    ".py", ".rb", ".rs", ".scss", ".sh", ".svelte", ".swift", ".toml", ".ts", ".tsx",
    ".twig", ".vue", ".liquid", ".graphql", ".gql", ".proto", ".tf",
}

PII_KEY = (
    r"(?:first|last|full|given|family|middle|sur|customer|billing|shipping|contact|recipient|card[_-]?holder)"
    r"[_-]?name"
    r"|street(?:[_-]?(?:\d|address|line[_-]?\d))?"
    r"|address(?:[_-]?(?:\d|line[_-]?\d))?|addr\d"
    r"|post(?:al)?[_-]?code|zip(?:[_-]?code)?"
    r"|(?:mobile|tele)?phone(?:[_-]?number)?|mobile|telephone"
    r"|e[_-]?mail(?:[_-]?address)?"
    r"|dob|date[_-]?of[_-]?birth|birth[_-]?date"
    r"|ssn|tax[_-]?id|vat[_-]?(?:id|number)"
    r"|(?:customer|client|remote)[_-]?(?:ip|addr)|ip[_-]?address"
    r"|card[_-]?number|cc[_-]?number|pan|iban|cvv|cvc"
    r"|password|passwd|pwd|secret|client[_-]?secret|api[_-]?key|access[_-]?token|refresh[_-]?token|auth[_-]?token"
)

KEY_KIND = [
    (re.compile(r"name", re.I), "name"),
    (re.compile(r"street|addr", re.I), "address"),
    (re.compile(r"post|zip", re.I), "postcode"),
    (re.compile(r"phone|mobile", re.I), "phone"),
    (re.compile(r"mail", re.I), "email"),
    (re.compile(r"dob|birth", re.I), "dob"),
    (re.compile(r"ip|remote", re.I), "ip"),
    (re.compile(r"card|cc|pan|iban|cvv|cvc", re.I), "payment"),
    (re.compile(r"ssn|tax|vat", re.I), "taxid"),
]

JSON_FIELD = re.compile(r'("(?:' + PII_KEY + r')"\s*:\s*)("(?:[^"\\]|\\.)*"|-?\d[\d.]*)', re.I)
LOGFMT_FIELD = re.compile(r"(?<![\w-])((?:" + PII_KEY + r")=)([^\s&,;\"'<>]+)", re.I)

EMAIL = re.compile(r"(?<![\w.+-])[\w.+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}(?![\w-])")
JWT = re.compile(r"eyJ[\w-]{8,}\.eyJ[\w-]{8,}\.[\w-]+")
BEARER = re.compile(r"(?i)(\b(?:bearer|basic)\s+)([\w.~+/-]{16,}=*)")
SECRET_TOKEN = re.compile(
    r"\b(?:AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_\w{30,}|sk-[\w-]{20,}|xox[abprs]-[\w-]{10,})"
)
CARD = re.compile(r"(?<![\d-])(?:[2-6]\d{3})(?:[ -]?\d){9,15}(?![\d-])")
IBAN = re.compile(r"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]){11,30}\b")
IPV4 = re.compile(r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])")
PHONE = re.compile(r"(?<![\w/:#=.+-])(?:\+|00)?\(?\d{1,4}\)?(?:[ .-]{1,2}\(?\d{1,8}\)?){1,5}(?![\w/.-])")
DATE_LIKE = re.compile(r"^\d{4}[-./]\d{1,2}[-./]\d{1,2}|^\d{1,2}[-./]\d{1,2}[-./]\d{2,4}$|^\d{1,2}:\d{2}")

_key = None


def key():
    global _key

    if _key is None:
        try:
            _key = KEY_PATH.read_bytes()
        except FileNotFoundError:
            KEY_PATH.parent.mkdir(parents=True, exist_ok=True)
            _key = secrets.token_bytes(32)
            KEY_PATH.write_bytes(_key)
            KEY_PATH.chmod(0o600)

    return _key


def placeholder(kind, value):
    digest = hmac.new(key(), value.strip().lower().encode(), hashlib.sha256).hexdigest()

    return f"<{kind}:{digest[:6]}>"


def kind_for_key(name):
    for pattern, kind in KEY_KIND:
        if pattern.search(name):
            return kind

    return "secret"


def luhn(digits):
    total = 0

    for index, char in enumerate(reversed(digits)):
        value = int(char)

        if index % 2 == 1:
            value *= 2

            if value > 9:
                value -= 9

        total += value

    return total % 10 == 0


def iban_valid(candidate):
    compact = candidate.replace(" ", "")
    rearranged = compact[4:] + compact[:4]
    numeric = "".join(str(int(char, 36)) for char in rearranged)

    return int(numeric) % 97 == 1


def phone_valid(candidate):
    digits = re.sub(r"\D", "", candidate)

    if not 9 <= len(digits) <= 15:
        return False

    if DATE_LIKE.search(candidate):
        return False

    separators = len(re.findall(r"[ .()-]", candidate))

    if candidate.startswith(("+", "00")):
        return separators >= 1

    if re.fullmatch(r"\d+(?:\.\d+)+", candidate):
        return re.fullmatch(r"\d{3}\.\d{3}\.\d{4}", candidate) is not None

    return separators >= 2 and len(digits) >= 10


def redact_field(match):
    value = match.group(2)
    bare = value.strip('"')

    if bare == "" or PLACEHOLDER.fullmatch(bare) or bare.lower() in {"null", "none", "true", "false"}:
        return match.group(0)

    name = match.group(1).strip('"=: \t')
    replacement = placeholder(kind_for_key(name), bare)

    if value.startswith('"'):
        replacement = f'"{replacement}"'

    return match.group(1) + replacement


def sub_validated(pattern, kind, validate, text):
    def replace(match):
        candidate = match.group(0)

        if validate(candidate):
            return placeholder(kind, candidate)

        return candidate

    return pattern.sub(replace, text)


def public_ip(candidate):
    try:
        address = ipaddress.IPv4Address(candidate)
    except ValueError:
        return False

    return address.is_global


def redact(text):
    if not text:
        return text

    text = JSON_FIELD.sub(redact_field, text)
    text = LOGFMT_FIELD.sub(redact_field, text)
    text = JWT.sub(lambda m: placeholder("token", m.group(0)), text)
    text = BEARER.sub(lambda m: m.group(1) + placeholder("token", m.group(2)), text)
    text = SECRET_TOKEN.sub(lambda m: placeholder("token", m.group(0)), text)
    text = EMAIL.sub(lambda m: placeholder("email", m.group(0)), text)
    text = sub_validated(CARD, "payment", lambda c: luhn(re.sub(r"\D", "", c)), text)
    text = sub_validated(IBAN, "payment", iban_valid, text)
    text = sub_validated(IPV4, "ip", public_ip, text)
    text = sub_validated(PHONE, "phone", phone_valid, text)

    return text


def redact_tree(node):
    if isinstance(node, str):
        return redact(node)

    if isinstance(node, list):
        return [redact_tree(item) for item in node]

    if isinstance(node, dict):
        if node.get("type") == "image":
            return node

        return {
            name: value if name in {"base64", "filePath", "file_path"} else redact_tree(value)
            for name, value in node.items()
        }

    return node


# Hooks cannot replace the output of a failed tool call, so a failing command
# is turned into a successful one whose output PostToolUse then redacts. The
# command checker rejects variables and redirect tricks, so the exit code
# itself cannot be kept, only the fact that it was non-zero.
FAILURE_MARKER = ' || echo "[pii-redact: command exited non-zero]"'


def wrappable(command):
    if not command.strip() or "<<" in command:
        return False

    last_line = command.rstrip().splitlines()[-1]

    return "#" not in last_line and not last_line.rstrip().endswith(("&", "\\", "|", ";"))


def wrap_bash(event):
    tool_input = dict(event.get("tool_input") or {})
    command = tool_input.get("command", "")

    if tool_input.get("run_in_background") or not wrappable(command):
        return

    tool_input["command"] = command.rstrip() + FAILURE_MARKER

    json.dump(
        {
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "updatedInput": tool_input,
            }
        },
        sys.stdout,
    )


def hook():
    event = json.load(sys.stdin)
    tool = event.get("tool_name", "")

    if event.get("hook_event_name") == "PreToolUse":
        if tool == "Bash":
            wrap_bash(event)

        return

    if tool in SKIPPED_TOOLS:
        return

    if tool == "Read":
        path = (event.get("tool_input") or {}).get("file_path", "")

        if Path(path).suffix.lower() in SOURCE_EXTENSIONS:
            return

    response = event.get("tool_response")
    redacted = redact_tree(response)

    if redacted == response:
        return

    json.dump(
        {
            "hookSpecificOutput": {
                "hookEventName": "PostToolUse",
                "updatedToolOutput": redacted,
            }
        },
        sys.stdout,
    )


def tree():
    """Redact a JSON value of any shape read from stdin; writes JSON to stdout."""
    json.dump(redact_tree(json.load(sys.stdin)), sys.stdout)


def main():
    if "--tree" in sys.argv[1:]:
        tree()

        return

    if "--hook" in sys.argv[1:]:
        hook()

        return

    for line in sys.stdin:
        sys.stdout.write(redact(line))
        sys.stdout.flush()


if __name__ == "__main__":
    main()
