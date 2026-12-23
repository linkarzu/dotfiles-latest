-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/images.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/images.lua
--
-- The image under the cursor, for the <leader>i keymaps: open in Preview (io),
-- show in Finder (if), copy path (ip), rename (iR), delete (id), hide its
-- preview (ih).
-- Each keymap had its own copy of the code that finds the image, which only
-- understood ./relative paths, so ~/ and / links and %20 in a path failed
-- (2026-12-23)

local M = {}

local function warn(msg)
  vim.notify(msg, vim.log.levels.WARN)
end

local function err(msg)
  vim.notify(msg, vim.log.levels.ERROR)
end

local function is_url(raw)
  return raw:match("^%a[%w+.-]+://") ~= nil
end

-- Images of a line, left to right: first and last are the 1-based columns of
-- the whole link, raw is the path as written, at the column where it starts
local function images_in(line)
  local images = {}
  local init = 1
  while true do
    local first, last, open = line:find("!%[[^%]]*%]()%b()", init)
    if not first then
      break
    end
    -- ![Image](<a b.png> "title"): the path without the <> and the title
    local raw_at = line:match("^%(%s*<?()", open)
    local inside = line:sub(raw_at, last - 1)
    local raw = line:sub(raw_at - 1, raw_at - 1) == "<" and inside:match("^[^>]*")
      or inside:gsub("%s+[\"'].*$", ""):gsub("%s+$", "")
    if raw ~= "" then
      table.insert(images, { first = first, last = last, raw = raw, at = raw_at, kind = "markdown" })
    end
    init = last + 1
  end
  if #images == 0 then
    init = 1
    while true do
      local first, last, at, raw = line:find('#?image%(%s*"()([^"]+)"', init)
      if not first then
        break
      end
      table.insert(images, { first = first, last = last, raw = raw, at = at, kind = "typst" })
      init = last + 1
    end
  end
  return images
end

-- Full path of a link written in buf, and if that file exists. Relative paths
-- are looked up next to the note, then in the cwd (typst books use the repo
-- root, also for paths that start with /)
local function resolve(buf, raw)
  local dir = vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
  local cwd = vim.fn.getcwd()
  local decoded = raw:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  local fallback
  -- decoded first, then as written: a file can have a real %20 in its name
  for _, path in ipairs({ decoded, raw }) do
    local tries
    if path:sub(1, 2) == "~/" then
      tries = { vim.env.HOME .. path:sub(2) }
    elseif path:sub(1, 1) == "/" then
      tries = { path }
      if vim.bo[buf].filetype == "typst" then
        table.insert(tries, cwd .. path)
      end
    else
      tries = { dir .. "/" .. path, cwd .. "/" .. path }
    end
    for _, try in ipairs(tries) do
      try = vim.fs.normalize(try, { expand_env = false })
      if vim.fn.filereadable(try) == 1 then
        return try, true
      end
      fallback = fallback or try
    end
  end
  return fallback, false
end

-- The image under the cursor, or the line's first one when the cursor isn't on
-- any. Warns and returns nil if the line has none
local function at_cursor()
  local buf = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local images = images_in(vim.api.nvim_get_current_line())
  local image = images[1]
  for _, candidate in ipairs(images) do
    if col + 1 >= candidate.first and col + 1 <= candidate.last then
      image = candidate
      break
    end
  end
  if not image then
    warn("No image found under the cursor")
    return nil
  end
  image.buf = buf
  image.row = row - 1
  image.url = is_url(image.raw)
  if not image.url then
    image.path, image.exists = resolve(buf, image.raw)
  end
  return image
end

-- Same, but only an image file that's on disk
local function file_at_cursor(url_msg)
  local image = at_cursor()
  if not image then
    return nil
  end
  if image.url then
    warn(url_msg)
    return nil
  end
  if not image.exists then
    err("Image file does not exist:\n" .. image.path)
    return nil
  end
  return image
end

local function run(cmd, done, failed)
  vim.system(cmd, { text = true }, function(res)
    vim.schedule(function()
      if res.code == 0 then
        vim.notify(done, vim.log.levels.INFO)
      else
        err(failed .. "\n" .. vim.trim(res.stderr or ""))
      end
    end)
  end)
end

local function save(buf)
  vim.api.nvim_buf_call(buf, function()
    -- "Update" saves only if the buffer has been modified since the last save
    vim.cmd("silent! update")
  end)
end

-- The image preview floats over the menus, close it first
local function close_preview()
  local ok, doc = pcall(require, "snacks.image.doc")
  if ok and doc.hover_close then
    pcall(doc.hover_close)
  end
end

-------------------------------------------------------------------------------
--                       Hide the preview
-------------------------------------------------------------------------------

-- Buffer and line where the preview stays closed, nil when none
local hidden

local function is_hidden()
  return hidden ~= nil
    and hidden.buf == vim.api.nvim_get_current_buf()
    and hidden.row == vim.api.nvim_win_get_cursor(0)[1]
end

-- Snacks opens the preview again on every cursor move, so closing it isn't
-- enough. Its autocmds keep their own reference to doc.hover, but hover looks up
-- doc.at_cursor each time, so that's the one to wrap: on the hidden line it
-- answers that there's no image
local snacks_at_cursor
local function wrap_snacks(doc)
  if snacks_at_cursor then
    return
  end
  snacks_at_cursor = doc.at_cursor
  doc.at_cursor = function(cb)
    snacks_at_cursor(function(...)
      if is_hidden() then
        return cb()
      end
      cb(...)
    end)
  end
end

-- Hides the preview of the image under the cursor to read its path. It's back
-- after leaving the line and returning, or with the same key (2026-12-23)
function M.toggle_preview()
  local doc = require("snacks.image.doc")
  wrap_snacks(doc)
  if is_hidden() then
    hidden = nil
    doc.hover()
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  snacks_at_cursor(function(src)
    if not src then
      return warn("No image found under the cursor")
    end
    hidden = { buf = buf, row = row }
    doc.hover_close()
    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "BufLeave", "WinLeave" }, {
      group = vim.api.nvim_create_augroup("linkarzu_image_hidden", { clear = true }),
      callback = function(ev)
        if ev.event:find("Leave") or not is_hidden() then
          hidden = nil
          return true
        end
      end,
    })
  end)
end

function M.open_preview()
  local image = file_at_cursor("URL image, use 'gx' to open it in the default browser.")
  if image then
    run({ "open", "-a", "Preview", image.path }, "Opened image in Preview: " .. image.path, "Failed to open in Preview")
  end
end

function M.open_finder()
  local image = file_at_cursor("URL image, use 'gx' to open it in the default browser.")
  if image then
    -- -R shows the file selected in its folder
    run({ "open", "-R", image.path }, "Opened image in Finder: " .. image.path, "Failed to open in Finder")
  end
end

function M.copy_path()
  local image = at_cursor()
  if not image then
    return
  end
  local path = image.url and image.raw or image.path
  vim.fn.setreg("+", path)
  if image.url or image.exists then
    vim.notify("Copied image path: " .. path, vim.log.levels.INFO)
  else
    warn("Copied image path, but the file does not exist: " .. path)
  end
end

-------------------------------------------------------------------------------
--                       Delete
-------------------------------------------------------------------------------

-- Only the link goes, and its line when nothing but a bullet is left. It was
-- :edit! and dd: the reload folded every heading again and dd on a closed fold
-- deleted the whole H2 (2026-12-23)
local function remove_link(image, mark)
  local buf = image.buf
  local ns = vim.api.nvim_create_namespace("linkarzu_images")
  local pos = vim.api.nvim_buf_get_extmark_by_id(buf, ns, mark, {})
  vim.api.nvim_buf_del_extmark(buf, ns, mark)
  local row, col = pos[1], pos[2]
  local line = row and vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  if not row or line:sub(col + 1, col + #image.text) ~= image.text then
    warn("The image link changed meanwhile, remove it by hand")
    return
  end
  local before, after = line:sub(1, col), line:sub(col + #image.text + 1)
  -- blog images have {: width="500" } right after the link
  after = after:gsub("^{:[^}]*}", "")
  local rest = vim.trim(before .. after)
  -- "- ", "1. ", "- [ ] " and "> " with no text left. A typst image( line
  -- isn't valid without the image, it goes whole
  local bare = rest:gsub("^[>%s]+", ""):gsub("^[-*+]%s*", ""):gsub("^%d+[.)]%s*", ""):gsub("^%[.%]%s*", "")
  if bare == "" or image.kind == "typst" then
    vim.api.nvim_buf_set_lines(buf, row, row + 1, false, {})
  else
    if after:match("^%s*$") then
      before, after = before:gsub("%s+$", ""), ""
    elseif before:match("%s$") then
      after = after:gsub("^%s+", "")
    end
    vim.api.nvim_buf_set_lines(buf, row, row + 1, false, { before .. after })
  end
  save(buf)
end

-- If the image is in the folder the note's own pasted images go to
-- (see dir_path in plugins/img-clip.lua)
local function is_note_image(image)
  local note = vim.api.nvim_buf_get_name(image.buf)
  local stem = vim.fn.fnamemodify(note, ":t:r"):gsub("%-archive$", "")
  local dir = vim.fs.dirname(image.path)
  local note_dir = vim.fs.normalize(vim.fs.dirname(note), { expand_env = false })
  return dir == note_dir .. "/" .. stem .. "-img" or (vim.g.neovim_mode == "skitty" and dir == note_dir .. "/img")
end

function M.delete()
  local image = file_at_cursor("URL image cannot be deleted from disk.")
  if not image then
    return
  end
  if vim.fn.executable("trash") == 0 then
    err("Trash utility not installed. In macOS run `brew install trash`")
    return
  end
  image.text = vim.api.nvim_get_current_line():sub(image.first, image.last)
  -- the mark follows the link if the note changes while the menu is open
  local ns = vim.api.nvim_create_namespace("linkarzu_images")
  local mark = vim.api.nvim_buf_set_extmark(image.buf, ns, image.row, image.first - 1, {})
  local function cancel()
    vim.api.nvim_buf_del_extmark(image.buf, ns, mark)
    vim.notify("Image deletion canceled.", vim.log.levels.INFO)
  end
  local shown = vim.fn.fnamemodify(image.path, ":~")

  local function delete_file()
    vim.fn.system({ "trash", image.path })
    if vim.fn.filereadable(image.path) == 0 then
      remove_link(image, mark)
      vim.notify("Image file moved to the trash: " .. shown, vim.log.levels.INFO)
      return
    end
    -- The trash fails on network drives, like for my blogpost. With rm the
    -- image doesn't go to the macOS trash, it's gone lamw25wmal
    vim.ui.select({ "yes", "no" }, { prompt = "Trash failed. Delete it for good with rm? " }, function(choice)
      if choice ~= "yes" then
        return cancel()
      end
      local ok, reason = os.remove(image.path)
      if not ok then
        vim.api.nvim_buf_del_extmark(image.buf, ns, mark)
        return err("Failed to delete image file: " .. tostring(reason))
      end
      remove_link(image, mark)
      vim.notify("Image file deleted with rm: " .. shown, vim.log.levels.INFO)
    end)
  end

  close_preview()
  -- An image that lives somewhere else (a ~/ link to a thumbnail in a video
  -- folder) is an original, so removing only the link comes first
  local own = is_note_image(image)
  local options = own and { "yes", "no" } or { "only the link", "trash the file too", "no" }
  local prompt = (own and "Delete image file? " or "Image outside this note's folder, delete? ") .. shown .. " "
  vim.ui.select(options, { prompt = prompt }, function(choice)
    if choice == "only the link" then
      remove_link(image, mark)
      vim.notify("Link removed, the file stays: " .. shown, vim.log.levels.INFO)
    elseif choice == "yes" or choice == "trash the file too" then
      delete_file()
    else
      cancel()
    end
  end)
end

-------------------------------------------------------------------------------
--                       Rename
-------------------------------------------------------------------------------

-- Every link of the note that points to the file gets the new name, however
-- it's written (./, ~/ or /), and no other image with the same filename
local function rename_links(buf, old_path, new_name)
  local count = 0
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local images = images_in(line)
    local changed = false
    -- right to left, so the columns of the ones before stay right
    for j = #images, 1, -1 do
      local image = images[j]
      if not is_url(image.raw) and resolve(buf, image.raw) == old_path then
        local name = new_name
        if image.kind == "markdown" and line:sub(image.at - 1, image.at - 1) ~= "<" then
          name = name:gsub("[%s%%()<>\"']", function(char)
            return string.format("%%%02X", char:byte())
          end)
        end
        local new_raw = (image.raw:match("^.*/") or "") .. name
        line = line:sub(1, image.at - 1) .. new_raw .. line:sub(image.at + #image.raw)
        changed = true
        count = count + 1
      end
    end
    if changed then
      vim.api.nvim_buf_set_lines(buf, i - 1, i, false, { line })
    end
  end
  return count
end

function M.rename()
  local image = file_at_cursor("URL images cannot be renamed.")
  if not image then
    return
  end
  close_preview()
  local dir = vim.fs.dirname(image.path)
  local ext = vim.fn.fnamemodify(image.path, ":e")
  local current = vim.fn.fnamemodify(image.path, ":t:r")
  vim.ui.input({ prompt = "Enter new name (without extension): ", default = current }, function(name)
    if not name or name == "" or name == current then
      return warn("Rename cancelled")
    end
    if name:find("/", 1, true) then
      return err("The name can't have a /")
    end
    local new_name = name .. (ext ~= "" and "." .. ext or "")
    local new_path = dir .. "/" .. new_name
    -- macOS sees Foo and foo as the same file, a change of case is fine
    if vim.fn.filereadable(new_path) == 1 and new_path:lower() ~= image.path:lower() then
      return err("File already exists: " .. new_path)
    end
    -- the links are matched by the file they find, so before it moves. Undone
    -- if the file can't be renamed
    local before = vim.api.nvim_buf_get_lines(image.buf, 0, -1, false)
    local count = rename_links(image.buf, image.path, new_name)
    local ok, reason = os.rename(image.path, new_path)
    if not ok then
      vim.api.nvim_buf_set_lines(image.buf, 0, -1, false, before)
      return err("Failed to rename image: " .. tostring(reason))
    end
    save(image.buf)
    vim.notify(("Image renamed, %d link%s updated"):format(count, count == 1 and "" or "s"), vim.log.levels.INFO)
  end)
end

return M
