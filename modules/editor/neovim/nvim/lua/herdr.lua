-- <C-h/j/k/l> move between windows, then on into herdr panes at the edge.
-- herdr hands these keys to nvim rather than moving itself while nvim is the
-- focused pane [file:modules/terminal/herdr/nav.js], so nvim moves herdr on.
if vim.env.HC_TERMINAL_ID == nil then
  return
end

local function nav(key, direction)
  return function()
    local win = vim.fn.winnr()
    vim.cmd.wincmd(key)
    if vim.fn.winnr() == win then
      vim.system({ "herdr-app", "do", "pane.go", "--direction", direction })
    end
  end
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", nav(key, direction), { silent = true, desc = "navigate " .. direction })
end
