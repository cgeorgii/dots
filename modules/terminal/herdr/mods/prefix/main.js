// tmux/zellij-style prefix: ctrl-s (keys.json) opens this popup, which takes
// the keyboard and runs the action bound to the next key. Any other key closes it.

import { View, div } from "gpui-kit";
import { h_flex } from "gpui-base";
import { run, props, closeOverlay, theme } from "herdr";

// Same letters as the tmux and zellij configs: v = split right, n = split down,
// x = close pane, c = new tab.
const ACTIONS = {
  v: { label: "split right", command: "pane.split", args: { direction: "right" } },
  n: { label: "split down", command: "pane.split", args: { direction: "down" } },
  x: { label: "close", command: "pane.close", args: {} },
  c: { label: "new tab", command: "tab.new", args: {} },
  // Stacks [file:modules/terminal/herdr/mods/dots-pane/meld.js].
  t: { label: "stack", command: "dots-pane.toggle", args: {} },
};

export default class Prefix extends View {
  init(_props, cx) {
    this.handle = cx.focus_handle();
    this.handle.focus();
  }

  render(cx) {
    const t = theme();
    const hint = (key, label) =>
      h_flex()
        .gap(6)
        .items_center()
        .child(div().px(6).rounded(4).bg(t.raised).text_color(t.foreground).child(key))
        .child(div().text_color(t.muted).child(label));
    return h_flex()
      .id("prefix")
      .track_focus(this.handle)
      .on_key_down((e, cx) => {
        cx.stop_propagation();
        closeOverlay(props().overlay);
        const action = ACTIONS[e.key];
        if (action) run(action.command, action.args);
      })
      .size_full()
      .px(12)
      .gap(14)
      .items_center()
      .rounded(8)
      .bg(t.popover)
      .text_size(12)
      .children(Object.entries(ACTIONS).map(([key, a]) => hint(key, a.label)))
      .child(hint("esc", "cancel"));
  }
}
