// PII redaction plugin for OpenCode.
//
// Ports the Claude Code pii-redact hooks to the OpenCode plugin API:
//   - execute.before wraps shell commands so failing commands still produce
//     redactable output (mirrors the Claude PreToolUse trick)
//   - execute.after redacts tool results before they enter session history
//   - prompt redacts the incoming user prompt before it reaches the model
//
// The redaction itself is done by the shared pii-redact script
// (nix/config/claude/pii-redact.py). Pass its path via plugin options:
//   { "package": "...", "options": { "redactor": "/nix/store/.../bin/pii-redact" } }
// Without options, "pii-redact" is looked up on PATH.
//
// Disable per project by adding "-kp.pii-redact" to `plugins` in that
// project's opencode.json(c).

import { Plugin } from "@opencode/plugin"
import { spawn } from "node:child_process"

// Mirrors SOURCE_EXTENSIONS in pii-redact.py: read output of source files
// stays exact so later edits keep matching the file.
const SOURCE_EXTENSIONS = new Set([
  ".c", ".cjs", ".cpp", ".cs", ".css", ".fish", ".go", ".h", ".hbs", ".html", ".java",
  ".js", ".jsx", ".kt", ".lua", ".md", ".mjs", ".mts", ".cts", ".nix", ".php", ".phtml",
  ".py", ".rb", ".rs", ".scss", ".sh", ".svelte", ".swift", ".toml", ".ts", ".tsx",
  ".twig", ".vue", ".liquid", ".graphql", ".gql", ".proto", ".tf",
])

// Mirrors SKIPPED_TOOLS in pii-redact.py: results that echo back content the
// model itself produced, or plain file paths.
const SKIPPED_TOOLS = new Set(["edit", "write", "patch", "glob"])

const FAILURE_MARKER = ' || echo "[pii-redact: command exited non-zero]"'

function run(redactor: string, args: string[], input: string): Promise<string> {
  return new Promise((resolve, reject) => {
    const child = spawn(redactor, args, { stdio: ["pipe", "pipe", "inherit"] })
    let out = ""
    child.stdout.setEncoding("utf8")
    child.stdout.on("data", (chunk) => (out += chunk))
    child.on("error", reject)
    child.on("close", (code) => {
      if (code === 0) resolve(out)
      else reject(new Error(`${redactor} exited with code ${code}`))
    })
    child.stdin.on("error", () => {})
    child.stdin.end(input)
  })
}

function extension(path: unknown): string {
  if (typeof path !== "string") return ""
  const dot = path.lastIndexOf(".")
  const slash = Math.max(path.lastIndexOf("/"), path.lastIndexOf("\\"))
  return dot > slash ? path.slice(dot).toLowerCase() : ""
}

export default Plugin.define({
  id: "kp.pii-redact",
  async setup(ctx) {
    const options = (ctx.options ?? {}) as { redactor?: unknown }
    const redactor = typeof options.redactor === "string" ? options.redactor : "pii-redact"

    // Fail open, like the Claude Code hooks did: a broken redactor must not
    // break every tool call; the error lands in the server log instead.
    const safe = async (text: string): Promise<string> => {
      try {
        return await run(redactor, [], text)
      } catch (error) {
        console.error(`[pii-redact] filter failed: ${error}`)
        return text
      }
    }

    const safeTree = async <T>(value: T): Promise<T> => {
      if (value == null) return value
      try {
        const redacted = await run(redactor, ["--tree"], JSON.stringify(value))
        return JSON.parse(redacted) as T
      } catch (error) {
        console.error(`[pii-redact] tree failed: ${error}`)
        return value
      }
    }

    // A failing shell command cannot have its output rewritten afterwards, so
    // it is turned into a succeeding one whose output execute.after redacts.
    // The exit code itself cannot be kept; data-handling.md documents the marker.
    await ctx.tool.hook("execute.before", (event) => {
      const tool = (event as { tool?: string }).tool
      if (tool !== "shell" && tool !== "bash") return
      const input = (event as { input?: { command?: unknown; background?: unknown } }).input
      if (!input || input.background) return
      const command = input.command
      if (typeof command !== "string" || !command.trim() || command.includes("<<")) return
      const lastLine = command.trimEnd().split("\n").pop() ?? ""
      if (lastLine.includes("#") || /[&\\|;]\s*$/.test(lastLine)) return
      input.command = command.trimEnd() + FAILURE_MARKER
    })

    await ctx.tool.hook("execute.after", async (event) => {
      const e = event as {
        tool?: string
        input?: { path?: unknown }
        status?: string
        result?: unknown
        error?: { message?: unknown }
      }
      const tool = e.tool ?? ""
      if (SKIPPED_TOOLS.has(tool)) return
      if (tool === "read" && SOURCE_EXTENSIONS.has(extension(e.input?.path))) return

      if (e.status === "completed" && e.result != null) {
        e.result = await safeTree(e.result)
      } else if (e.status === "error" && e.error != null) {
        const message = e.error.message
        if (typeof message === "string" && message.trim()) {
          try {
            e.error.message = await safe(message)
          } catch {
            // Error objects may be frozen; the shell marker covers failures.
          }
        }
      }
    })

    await ctx.session.hook("prompt", async (event) => {
      const text = event.prompt.text
      if (typeof text === "string" && text.trim()) {
        event.prompt.text = await safe(text)
      }
    })
  },
})
