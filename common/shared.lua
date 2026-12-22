-- ==========================================================================
-- Code shared by sequence-to-scenes.lua and sequence-to-sources.lua.
-- tools/sync.py copies this file into both scripts, so that each one is a single
-- self-contained file. Edit it here, run tools/sync.py and reload the scripts.
--
-- Depends on what each script defines before it: `obs`, LIST_KEY, the texts (LOCALES,
-- TEXTS and MSG, generated from locale/*.ini) and these texts of each script's own
-- section: list_label, trail_option, scope_preview and scope_all.
-- ==========================================================================
-- Alone, this file does not see those definitions nor who uses its functions:
---@diagnostic disable: undefined-global, unused-local, unused-function

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function log(level, context, msg)
    if context then msg = "[" .. context .. "] " .. msg end
    obs.script_log(level, msg)
end

-- The scenes and sources scripts put one of these marks at the end of the name of
-- the last items shown. They are not part of the real name: lists and comparisons
-- use the name without the mark.
local MARK_ON_AIR = "  🔴"                       -- in Program right now
local TRAIL_MARKS = { "  ⭕", "  ●", "  •" }    -- last, second to last, third to last
local MARKS = { MARK_ON_AIR, TRAIL_MARKS[1], TRAIL_MARKS[2], TRAIL_MARKS[3] }
local HAND = "👈"         -- visible item (sources script), after the trail mark
local EMPTY_SLOT = "  ⚫"  -- in place of the trail mark, to align the hand

local function unmarked(name)
    local before = name:match("^(.-)%s*" .. HAND .. "$")
    if before then name = before:match("^(.-)%s+" .. trim(EMPTY_SLOT) .. "$") or before end
    for _, mark in ipairs(MARKS) do
        local clean = name:match("^(.-)%s+" .. trim(mark) .. "$")
        if clean then return clean end
    end
    return name
end

-- Scene or source with this name, with or without a mark (with a reference; the
-- caller releases it) or nil. `lookup` is the OBS function that finds the exact name.
local function find_source(name, lookup)
    lookup = lookup or obs.obs_get_source_by_name
    for _ = 1, 2 do   -- the mark may change during the search
        local src = lookup(name)
        if src ~= nil then return src end
        for _, mark in ipairs(MARKS) do
            src = lookup(name .. mark)
            if src ~= nil then return src end
        end
    end
    return nil
end

-- Non-empty lines of the scene list
local function read_lines(settings)
    local lines = {}
    local arr = obs.obs_data_get_array(settings, LIST_KEY)
    if arr then
        for i = 0, obs.obs_data_array_count(arr) - 1 do
            local item = obs.obs_data_array_item(arr, i)
            local line = unmarked(trim(obs.obs_data_get_string(item, "value")))
            obs.obs_data_release(item)
            if line ~= "" then lines[#lines + 1] = line end
        end
        obs.obs_data_array_release(arr)
    end
    return lines
end

local function write_lines(settings, lines)
    local arr = obs.obs_data_array_create()
    for _, v in ipairs(lines) do
        local item = obs.obs_data_create()
        obs.obs_data_set_string(item, "value", v)
        obs.obs_data_array_push_back(arr, item)
        obs.obs_data_release(item)
    end
    obs.obs_data_set_array(settings, LIST_KEY, arr)
    obs.obs_data_array_release(arr)
end

-- The Scripts window does not redraw the list when a scene is renamed: it keeps
-- showing the old name and, if the user edits the list like that, OBS writes the
-- old name back. Here old names are replaced by the current ones, and duplicated
-- scenes leave the list.
local renamed = {}             -- [old name] = new name, of listed scenes
local list_fixed = false       -- the screen still shows the list before the fix
local duplicates = {}          -- names removed from the list, for the warning
local function fix_list(settings)
    local lines, seen, changed = {}, {}, false
    for _, name in ipairs(read_lines(settings)) do
        local current = name
        for _ = 1, 20 do   -- follows renames in a row (A -> B -> C)
            if not renamed[current] then break end
            local src = find_source(current)
            if src then   -- a scene with this name exists: it wins
                obs.obs_source_release(src)
                break
            end
            current = renamed[current]
        end
        if seen[current] then
            duplicates[#duplicates + 1] = current
            changed = true
        else
            seen[current] = true
            lines[#lines + 1] = current
            if current ~= name then changed = true end
        end
    end
    if changed then
        write_lines(settings, lines)
        list_fixed = true
    end
end

-- A scene was renamed in OBS: change the name in the list. Returns true if it was there.
local function rename_in_list(settings, old, new)
    local lines = read_lines(settings)
    for i, name in ipairs(lines) do
        if name == old then
            lines[i] = new
            renamed[old], renamed[new] = new, nil
            write_lines(settings, lines)
            return true
        end
    end
    return false
end

local function scene_exists(name)
    local src = find_source(name)
    if not src then return false end
    local exists = obs.obs_scene_from_source(src) ~= nil   -- may be a source's name
    obs.obs_source_release(src)
    return exists
end

-- "<b>name</b>, <b>name</b>": the warning text is shown as HTML
local function in_bold(names)
    local parts = {}
    for i, name in ipairs(names) do
        parts[i] = "<b>" .. name:gsub("&", "&amp;"):gsub("<", "&lt;") .. "</b>"
    end
    return table.concat(parts, ", ")
end

-- --------------------------------------------------------------------------
-- Language of the texts
-- --------------------------------------------------------------------------

local LANGUAGE_KEY = "language"   -- "auto" (the OBS language) or one of LOCALES

-- Language of the OBS interface among the script's ones: the same locale, or else the
-- same language of another country (pt-PT -> pt-BR), or else the first locale
local function obs_language()
    local locale = obs.obs_get_locale and obs.obs_get_locale() or ""
    if TEXTS[locale] then return locale end
    local language = locale:match("^(%a+)")
    for _, l in ipairs(LOCALES) do
        if l:match("^(%a+)") == language then return l end
    end
    return LOCALES[1]
end

-- Fills MSG with the texts of `choice` ("auto" or empty = the OBS language). The
-- first locale fills in whatever the chosen one lacks.
local function set_language(choice)
    local lang = TEXTS[choice] and choice or obs_language()
    for key in pairs(MSG) do MSG[key] = nil end
    for key, text in pairs(TEXTS[LOCALES[1]]) do MSG[key] = text end
    for key, text in pairs(TEXTS[lang]) do MSG[key] = text end
end

-- Texts of the script screen, to redraw it in another language: [property name] = key
-- of its text in MSG, or f(prop, props, settings) that redraws the property
local screen = {}

-- Text `key` of property `name`, noted to be redrawn
local function label(name, key)
    screen[name] = key
    return MSG[key]
end

local function redraw_with(name, f) screen[name] = f end

local function redraw_screen(props, settings)
    for name, how in pairs(screen) do
        local prop = obs.obs_properties_get(props, name)
        if prop then
            if type(how) == "function" then how(prop, props, settings)
            else obs.obs_property_set_description(prop, MSG[how]) end
        end
    end
end

-- "Automatic (OBS: <language>)" and then each language, by its own name
local function fill_languages(list)
    obs.obs_property_list_clear(list)
    local auto = MSG.language_auto:format(TEXTS[obs_language()].language_name)
    obs.obs_property_list_add_string(list, auto, "auto")
    for _, l in ipairs(LOCALES) do
        obs.obs_property_list_add_string(list, TEXTS[l].language_name, l)
    end
end

-- Puts the language option on screen; changing it redraws the screen at once
local function add_language_option(props)
    local list = obs.obs_properties_add_list(props, LANGUAGE_KEY, MSG.language_label,
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    fill_languages(list)
    redraw_with(LANGUAGE_KEY, fill_languages)
    obs.obs_property_set_modified_callback(list, function(ps, _, settings)
        set_language(obs.obs_data_get_string(settings, LANGUAGE_KEY))
        redraw_screen(ps, settings)
        return true
    end)
end

-- Shows on screen the listed names that match no scene and the ones removed as
-- duplicates (or hides the warning). Returns true if the warning changed and the
-- screen must be redrawn.
local function update_warning(props, settings)
    local missing, sentences = {}, {}
    for _, name in ipairs(read_lines(settings)) do
        if not scene_exists(name) then missing[#missing + 1] = name end
    end
    if #missing > 0 then
        sentences[1] = (#missing == 1 and MSG.scene_missing_one or MSG.scene_missing_many)
                       .. in_bold(missing) .. MSG.scene_missing_hint
    end
    if #duplicates > 0 then
        sentences[#sentences + 1] = MSG.duplicate_removed .. in_bold(duplicates) .. "."
        duplicates = {}
    end
    local text = table.concat(sentences, "<br>")
    local warning = obs.obs_properties_get(props, "name_warning")
    if (obs.obs_property_description(warning) or "") == text then return false end
    obs.obs_property_set_description(warning, text)
    obs.obs_property_set_visible(warning, text ~= "")
    return true
end

-- Puts the scene list on screen and, below it, the warning about bad names
local function add_list(props, settings)
    local list = obs.obs_properties_add_editable_list(props, LIST_KEY,
        label(LIST_KEY, "list_label"), obs.OBS_EDITABLE_LIST_TYPE_STRINGS, nil, nil)
    -- List edited: OBS already called script_update, which fixed old and
    -- duplicated names; returning true asks for a redraw
    obs.obs_property_set_modified_callback(list, function(ps, _, new_settings)
        local redraw = list_fixed
        list_fixed = false
        return update_warning(ps, new_settings) or redraw
    end)
    local warning = obs.obs_properties_add_text(props, "name_warning", "", obs.OBS_TEXT_INFO)
    obs.obs_property_text_set_info_type(warning, obs.OBS_TEXT_INFO_WARNING)
    obs.obs_property_set_visible(warning, false)
    redraw_with("name_warning", function(_, ps, s) update_warning(ps, s) end)
    if settings then update_warning(props, settings) end
end

-- Old and new name of a "source_rename" signal, without the marks (nil if missing)
local function rename_names(cd)
    local old = obs.calldata_string(cd, "prev_name")
    local new = obs.calldata_string(cd, "new_name")
    if not old or not new then return nil end
    return unmarked(old), unmarked(new)
end

-- OBS does not keep the keys of a script's hotkeys: each script saves them in its
-- settings, under `key`
local function load_hotkey(settings, key, id)
    local keys = obs.obs_data_get_array(settings, key)
    if keys then
        obs.obs_hotkey_load(id, keys)
        obs.obs_data_array_release(keys)
    end
end

local function save_hotkey(settings, key, id)
    local keys = obs.obs_hotkey_save(id)
    obs.obs_data_set_array(settings, key, keys)
    obs.obs_data_array_release(keys)
end

local function escape_pattern(s)  -- escapes the magic characters of Lua patterns
    return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

local function get_info(item, info)
    if obs.obs_sceneitem_get_info2 then obs.obs_sceneitem_get_info2(item, info)
    else obs.obs_sceneitem_get_info(item, info) end
end

local function set_info(item, info)
    if obs.obs_sceneitem_set_info2 then obs.obs_sceneitem_set_info2(item, info)
    else obs.obs_sceneitem_set_info(item, info) end
end

-- OBS replaces the global error() with a version that only writes to the log and
-- does NOT stop the function. assert() still really stops it.
local function abort(err) assert(false, tostring(err)) end

-- "Expected" errors (configuration, files) become log messages
local FAILURE_PREFIX = "failure::"
local function fail(msg) abort(FAILURE_PREFIX .. msg) end

-- Logs an error caught by pcall: an expected failure as is, any other as unexpected
local function report(context, err)
    local expected = tostring(err):match(FAILURE_PREFIX .. "(.*)$")
    log(obs.LOG_ERROR, context, expected or MSG.unexpected:format(tostring(err)))
end

-- --------------------------------------------------------------------------
-- Types of source a sequence can be made of. Everything that depends on the type
-- is here; to support another one, add an entry. The items of a sequence are all of
-- the reference's type.
--   file_key  setting that holds the file
--   audio     the source has audio: the copies get the reference's audio settings
--   check     (optional) f(settings) -> message if the reference cannot be used
--   tip       (optional) f(settings) -> advice for the log, or nil
-- --------------------------------------------------------------------------

local KINDS = {
    image_source = { file_key = "file" },
    ffmpeg_source = {   -- Media source (videos)
        file_key = "local_file",
        audio = true,
        check = function(s)
            if not obs.obs_data_get_bool(s, "is_local_file") then return MSG.media_not_local end
        end,
        tip = function(s)
            if not obs.obs_data_get_bool(s, "close_when_inactive") then return MSG.media_tip end
        end,
    },
}

-- Type of the source (an entry of KINDS) or nil if a sequence cannot be made of it
local function kind_of(src)
    return KINDS[obs.obs_source_get_unversioned_id(src)]
end

-- Reads a reference: returns its file, the reason why it cannot be used (or nil) and
-- an advice about its settings for the log (or nil)
local function read_reference(src)
    local kind = kind_of(src)
    local s = obs.obs_source_get_settings(src)
    local file = obs.obs_data_get_string(s, kind.file_key)
    local problem = kind.check and kind.check(s)
    local tip = kind.tip and kind.tip(s)
    obs.obs_data_release(s)
    return file, problem, tip
end

-- Audio settings of a source (not in its settings) copied to the copies
local AUDIO_PROPS = {
    { "obs_source_get_volume",          "obs_source_set_volume" },
    { "obs_source_muted",               "obs_source_set_muted" },
    { "obs_source_get_balance_value",   "obs_source_set_balance_value" },
    { "obs_source_get_sync_offset",     "obs_source_set_sync_offset" },
    { "obs_source_get_monitoring_type", "obs_source_set_monitoring_type" },
    { "obs_source_get_audio_mixers",    "obs_source_set_audio_mixers" },
}

local function copy_audio(from, to)
    for _, pair in ipairs(AUDIO_PROPS) do
        if obs[pair[1]] and obs[pair[2]] then obs[pair[2]](to, obs[pair[1]](from)) end
    end
    -- "Hide" in the audio mixer is kept by OBS in the private settings
    local ps_from = obs.obs_source_get_private_settings(from)
    local ps_to = obs.obs_source_get_private_settings(to)
    obs.obs_data_set_bool(ps_to, "mixer_hidden", obs.obs_data_get_bool(ps_from, "mixer_hidden"))
    obs.obs_data_release(ps_from)
    obs.obs_data_release(ps_to)
end

-- New source `name` like the reference (type, settings, filters and, with audio, the
-- audio settings), showing `file`. With a reference: the caller releases it. Or nil.
local function copy_source(ref_src, name, file)
    local kind = kind_of(ref_src)
    local s_ref = obs.obs_source_get_settings(ref_src)
    local s_new = obs.obs_data_create_from_json(obs.obs_data_get_json(s_ref))
    obs.obs_data_release(s_ref)
    obs.obs_data_set_string(s_new, kind.file_key, file)
    local src = obs.obs_source_create(obs.obs_source_get_id(ref_src), name, s_new, nil)
    obs.obs_data_release(s_new)
    if not src then return nil end
    obs.obs_source_copy_filters(src, ref_src)
    if kind.audio then copy_audio(ref_src, src) end
    return src
end

-- Calls f(item, source, name) for each loose item of the scene, bottom to top
local function for_each_item(scene, f)
    local items = obs.obs_scene_enum_items(scene)
    local ok, err = pcall(function()
        for _, item in ipairs(items) do
            local src = obs.obs_sceneitem_get_source(item)
            f(item, src, obs.obs_source_get_name(src))
        end
    end)
    obs.sceneitem_list_release(items)
    if not ok then abort(err) end
end

-- Like for_each_item, but also goes into the scene's groups (OBS does not nest groups)
local function for_each_item_with_groups(scene, f)
    for_each_item(scene, function(item, src, name)
        f(item, src, name)
        if obs.obs_sceneitem_is_group(item) then
            for_each_item(obs.obs_sceneitem_group_get_scene(item), f)
        end
    end)
end

-- Calls f(scene, name) for each scene, in the order of the OBS list
local function for_each_scene(f)
    local scenes = obs.obs_frontend_get_scenes()
    if not scenes then return end
    local ok, err = pcall(function()
        for _, s in ipairs(scenes) do
            local scene = obs.obs_scene_from_source(s)
            if scene then f(scene, obs.obs_source_get_name(s)) end
        end
    end)
    obs.source_list_release(scenes)
    if not ok then abort(err) end
end

-- Is some source or scene of `names` ({ [name] = true }) inside a scene that is not in
-- `except` ({ [scene name] = true })? Returns its name and that scene's, or nil.
local function find_use(names, except)
    local used, where
    for_each_scene(function(scene, scene_name)
        if except[unmarked(scene_name)] then return end
        for_each_item_with_groups(scene, function(_, _, name)
            if names[name] then used, where = name, unmarked(scene_name) end
        end)
    end)
    return used, where
end

-- "01 - talk (REF)" -> "talk", 2 (text and number of digits);
-- names outside the pattern -> nil
local function parse_reference(name)
    local digits, text = unmarked(name):match("^%s*(0*1)%s*%-%s*(.-)%s*%([Rr][Ee][Ff]%)%s*$")
    if not digits or text == "" then return nil end
    return text, #digits
end

local function base_name(path)
    return path:match("([^/\\]+)$") or path
end

local function split_ext(base)
    local stem, ext = base:match("^(.*)(%.[^%.]+)$")
    return stem or base, ext or ""
end

local MAX_MISSING = 50   -- more gaps than this = stray file in the folder

-- From the reference file, returns files, problems, base:
--   files    = { [1] = path, [2] = path, ... } with no gaps; "" = item without a file
--   problems = { [k] = reason } of the items left without a file
-- The number of the reference file is the starting point (base):
--   Slide1.JPG  (base 1): item 1 = Slide1,  item 2 = Slide2,  ...
--   foobar-2.jpg (base 2): item 1 = foobar-2, item 2 = foobar-3, ...
-- Files numbered below the base are ignored (e.g. foobar-1.jpg).
-- When in doubt the item is left without a file, instead of guessing:
--   - repeated number (Slide8.JPG and Slide08.JPG);
--   - number missing in the middle of the sequence (14 exists, but not 13).
local function list_files(ref_file)
    local folder = ref_file:match("^(.*)[/\\][^/\\]+$")
    local stem, ext = split_ext(base_name(ref_file))
    local file_prefix, ref_num = stem:match("^(.-)(%d+)$")
    if not folder or not file_prefix then
        fail(MSG.bad_reference_file:format(ref_file))
    end
    local base = tonumber(ref_num)

    local dir = obs.os_opendir(folder)
    if not dir then fail(MSG.missing_folder:format(folder)) end

    local pattern = "^" .. escape_pattern(file_prefix:lower()) .. "(%d+)"
                    .. escape_pattern(ext:lower()) .. "$"
    local found, last, distinct = {}, 0, 0   -- [k] = { names with that number }
    local entry = obs.os_readdir(dir)
    while entry do
        if not entry.directory then
            local num = tonumber(entry.d_name:lower():match(pattern) or "")
            if num and num >= base then
                local k = num - base + 1
                if not found[k] then
                    found[k] = {}
                    distinct = distinct + 1
                end
                table.insert(found[k], entry.d_name)
                if k > last then last = k end
            end
        end
        entry = obs.os_readdir(dir)
    end
    obs.os_closedir(dir)

    -- Safety: without the reference file itself (empty folder, files not copied
    -- yet, wrong path), nothing is touched.
    if not found[1] then
        fail(MSG.reference_not_in_folder:format(base_name(ref_file)))
    end

    -- Safety: with purely numeric names (1.jpg, 2.jpg), a stray 20251221.jpg in
    -- the folder would become a sequence of millions of items.
    if last - distinct > MAX_MISSING then
        fail(MSG.numbering_gap:format(found[last][1]))
    end

    local files, problems = { ref_file }, {}   -- item 1 is the reference itself
    for k = 2, last do
        local names = found[k]
        if not names then
            files[k] = ""
            problems[k] = MSG.missing_number:format(k + base - 1)
        elseif #names > 1 then
            table.sort(names)
            files[k] = ""
            problems[k] = MSG.same_number:format(table.concat(names, ", "))
        else
            files[k] = folder .. "/" .. names[1]
        end
    end
    return files, problems, base
end

local function item_index(scene, target)
    local target_id = obs.obs_sceneitem_get_id(target)
    local i, idx = 0, 0
    for_each_item(scene, function(item)   -- 0 = bottom layer
        if obs.obs_sceneitem_get_id(item) == target_id then idx = i end
        i = i + 1
    end)
    return idx
end

-- Properties of the item in the scene (not of the source) that the scripts copy to the
-- created items. Each pair is only used if the function exists in this OBS.
local ITEM_PROPS = {
    { "obs_sceneitem_get_scale_filter",    "obs_sceneitem_set_scale_filter" },
    { "obs_sceneitem_get_blending_mode",   "obs_sceneitem_set_blending_mode" },
    { "obs_sceneitem_get_blending_method", "obs_sceneitem_set_blending_method" },
    { "obs_sceneitem_locked",              "obs_sceneitem_set_locked" },  -- last
}

local INTERVAL_MS = 100   -- of the timer that checks what is being shown

-- Trail of the last items shown, per sequence
local TRAIL_KEY = "trail"   -- option in the settings
local trails = {}           -- [sequence] = names shown, from the last to the oldest

-- What the last check saw in Program, in each script's own form; nil = check again
local in_program = nil

-- Forgets the items shown. May come from the hotkey thread: whoever touches the names is
-- the next check, which keeps marked only what is on air.
local function clear_trail()
    trails, in_program = {}, nil
end

-- Puts `name` at the start of the trail, without repeating and within the maximum size
local function add_to_trail(sequence, name)
    local new = { name }
    for _, previous in ipairs(trails[sequence] or {}) do
        if previous ~= name and #new < #TRAIL_MARKS then new[#new + 1] = previous end
    end
    trails[sequence] = new
end

-- A source or scene changed its name in OBS: the trail follows
local function rename_in_trails(old, new)
    if trails[old] then trails[new], trails[old] = trails[old], nil end
    for _, trail in pairs(trails) do
        for i, name in ipairs(trail) do
            if name == old then trail[i] = new end
        end
    end
end

-- { [name] = mark } of all trails; on_air = { [name] = true } of the ones shown now
local function trail_marks(on_air)
    local marks = {}
    for _, trail in pairs(trails) do
        for i, name in ipairs(trail) do
            marks[name] = on_air[name] and MARK_ON_AIR or TRAIL_MARKS[i]
        end
    end
    return marks
end

-- Renaming can only be done on the UI thread: the OBS source list changes the row's
-- text on the thread of whoever renamed, and outside the UI that leaves old names on
-- screen or crashes OBS. The timer runs on another thread, so it only stores here the
-- marks to apply and asks OBS to save; OBS calls script_save on the UI thread, and that
-- is where the names change. (Each changed name would make OBS save the collection
-- anyway.)
local pending_marks = nil   -- { [name] = mark } or nil

local function request_marks(marks)
    pending_marks = marks or pending_marks
    if pending_marks then obs.obs_frontend_save() end   -- does not wait
end

local function draw_trail_option(option)
    obs.obs_property_set_description(option, MSG.trail_option)
    obs.obs_property_set_long_description(option, MSG.trail_option_long)
end

local function add_trail_option(props)
    draw_trail_option(obs.obs_properties_add_bool(props, TRAIL_KEY, ""))
    redraw_with(TRAIL_KEY, draw_trail_option)
end

-- Hotkeys: list of { key, name, text, action }. `name` identifies the hotkey in OBS
-- and must never change; `key` is where its keys are saved; `text` is the key of its
-- description in MSG.
local function register_hotkeys(settings, hotkeys)
    for _, h in ipairs(hotkeys) do
        h.id = obs.obs_hotkey_register_frontend(h.name, MSG[h.text],
            function(pressed) if pressed then h.action() end end)
        load_hotkey(settings, h.key, h.id)
    end
end

local function save_hotkeys(settings, hotkeys)
    for _, h in ipairs(hotkeys) do save_hotkey(settings, h.key, h.id) end
end

-- Descriptions in the current language (they show when Settings is reopened)
local function relabel_hotkeys(hotkeys)
    for _, h in ipairs(hotkeys) do
        if h.id then obs.obs_hotkey_set_description(h.id, MSG[h.text]) end
    end
end

-- What the Generate and Delete hotkeys act on (the buttons act on all)
local SCOPE_KEY = "hotkey_scope"
local SCOPE_PREVIEW, SCOPE_ALL = "preview", "all"

local function draw_scope_option(scope)
    obs.obs_property_set_description(scope, MSG.scope_label)
    obs.obs_property_list_clear(scope)
    obs.obs_property_list_add_string(scope, MSG.scope_preview, SCOPE_PREVIEW)
    obs.obs_property_list_add_string(scope, MSG.scope_all, SCOPE_ALL)
end

local function add_scope_option(props)
    draw_scope_option(obs.obs_properties_add_list(props, SCOPE_KEY, "",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING))
    redraw_with(SCOPE_KEY, draw_scope_option)
end

-- The hotkey runs outside the UI thread, and scenes and sources can only be created,
-- deleted and renamed on it. So the hotkey only stores the action and asks OBS to
-- save; OBS calls script_save on the UI thread, which takes the action and runs it
-- (like the trail marks).
local pending_action = nil   -- "generate", "delete" or nil

local function request_action(action)
    pending_action = action
    obs.obs_frontend_save()   -- does not wait
end

-- The requested action, which leaves the queue, or nil
local function take_action()
    local action = pending_action
    pending_action = nil
    return action
end
