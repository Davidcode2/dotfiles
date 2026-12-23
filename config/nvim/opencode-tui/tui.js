import { createServer } from "node:http";
import { Plugin } from "@opencode/plugin/tui";

function snapshot({ keymap, ui }) {
  const route = ui.router.current();
  const state = JSON.stringify([route.type, route.sessionID, route.id, route.name, keymap.mode.current()]);
  const commands = keymap.commands()
    .filter(({ id, title }) => id && title)
    .map(({ id, title, group }) => ({ id, title, group, keys: keymap.shortcuts(id) }));
  return { state, commands, sessionID: route.sessionID };
}

function respond(response, status, result) {
  response.writeHead(status, { "Content-Type": "application/json" });
  response.end(JSON.stringify(result));
}

function handle(context, request, response) {
  const url = new URL(request.url, "http://localhost");
  if (request.method === "GET" && url.pathname === "/commands") {
    return respond(response, 200, snapshot(context));
  }
  if (request.method !== "POST" || url.pathname !== "/dispatch") {
    return respond(response, 404, { error: "Unknown palette operation" });
  }
  const { state, commands } = snapshot(context);
  const id = url.searchParams.get("id");
  if (url.searchParams.get("state") !== state || !commands.some((command) => command.id === id)) {
    return respond(response, 409, { error: "OpenCode's command context changed. Reopen the palette." });
  }
  context.keymap.dispatch(id);
  respond(response, 200, { dispatched: true });
}

export default Plugin.define({
  id: "dotfiles.nvim-telescope",
  setup(context) {
    const socket = process.env.WORK_OPENCODE_TUI_SOCKET;
    if (!socket) return;
    const server = createServer((request, response) => {
      try {
        handle(context, request, response);
      } catch {
        respond(response, 500, { error: "OpenCode could not dispatch the command" });
      }
    });
    server.on("error", () => context.ui.toast.show({ message: "Neovim palette socket unavailable", variant: "error" }));
    server.listen(socket);
    return () => { server.close(); };
  },
});
