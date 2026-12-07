// ctrl-h/j/k/l (keys.json) open one of the nav-<direction> mods as an
// invisible popup, since a key can't pass a mod its direction and a mod only
// hears key commands while shown. It closes at once, then either hands the key
// to nvim, which moves between its own windows and calls pane.go back at the
// edge [file:modules/editor/neovim/nvim/lua/herdr.lua], or moves between panes.
// herdr.nix builds those mods from this file, appending their default export:
// herdr only loads modules from inside a mod's own folder.

import { View, div } from "gpui-kit";
import { run, props, closeOverlay, focused, panes, exec } from "herdr";

const KEYS = { left: "ctrl+h", down: "ctrl+j", up: "ctrl+k", right: "ctrl+l" };

export function nav(direction) {
  return class Nav extends View {
    init(_props, cx) {
      cx.spawn(async () => {
        const f = focused();
        const pane = f?.pane ? panes().find((p) => p.pane === f.pane) : null;
        closeOverlay(props().overlay);
        if (pane?.terminal && pane.program?.key === "nvim") {
          await exec("hc", ["keys", pane.terminal, KEYS[direction]]);
        } else {
          run("pane.go", { direction });
        }
      });
    }

    render() {
      return div();
    }
  };
}
