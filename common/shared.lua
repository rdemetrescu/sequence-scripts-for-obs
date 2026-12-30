-- ==========================================================================
-- Code shared by sequence-to-scenes.lua and sequence-to-sources.lua.
-- tools/sync.py copies this file into both scripts, so that each one is a single
-- self-contained file. Edit it here, run tools/sync.py and reload the scripts.
--
-- Depends on what each script defines before it: `obs`, VERSION, LIST_KEY, `cfg`,
-- `renaming`, the texts (LOCALES, TEXTS and MSG, generated from locale/*.ini) and these
-- texts of each script's own section: description, list_label, trail_option and
-- format_full.
--
-- direct-to-program.lua, in its own repository, has a similar copy of the scene list,
-- language and hotkey routines: a fix here may be needed there too.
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
-- caller releases it) or nil
local function find_source(name)
    local lookup = obs.obs_get_source_by_name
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

local function scene_exists(name)
    local src = find_source(name)
    if not src then return false end
    local exists = obs.obs_scene_from_source(src) ~= nil   -- may be a source's name
    obs.obs_source_release(src)
    return exists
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
            if scene_exists(current) then break end   -- it wins over the rename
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

-- A source was renamed in OBS: if it is a scene, change the name in the list. Returns true
-- if it was there.
local function rename_in_list(settings, old, new)
    if not scene_exists(new) then return false end   -- another source with the name of a row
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

-- A warning on screen, hidden until set_warning gives it a text
local function add_warning(props, name)
    local warning = obs.obs_properties_add_text(props, name, "", obs.OBS_TEXT_INFO)
    obs.obs_property_text_set_info_type(warning, obs.OBS_TEXT_INFO_WARNING)
    obs.obs_property_set_visible(warning, false)
end

-- Changes the text of a warning ("" hides it). Returns true if it changed and the screen
-- must be redrawn.
local function set_warning(props, name, text)
    local warning = obs.obs_properties_get(props, name)
    if (obs.obs_property_description(warning) or "") == text then return false end
    obs.obs_property_set_description(warning, text)
    obs.obs_property_set_visible(warning, text ~= "")
    return true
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
    return set_warning(props, "name_warning", table.concat(sentences, "<br>"))
end

-- Puts the scene list on screen and, below it, the warning about bad names.
-- also(props) (optional): updates another warning when the list is edited; returns true if
-- it changed
local function add_list(props, settings, also)
    local list = obs.obs_properties_add_editable_list(props, LIST_KEY,
        label(LIST_KEY, "list_label"), obs.OBS_EDITABLE_LIST_TYPE_STRINGS, nil, nil)
    -- List edited: OBS already called script_update, which fixed old and
    -- duplicated names; returning true asks for a redraw
    obs.obs_property_set_modified_callback(list, function(ps, _, new_settings)
        local redraw = list_fixed
        list_fixed = false
        local changed = update_warning(ps, new_settings)
        local also_changed = also and also(ps)
        return changed or also_changed or redraw
    end)
    add_warning(props, "name_warning")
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
--   exts      extensions a sequence with descriptions in the file names may mix
--   audio     the source has audio: the copies get the reference's audio settings
--   check     (optional) f(settings) -> message if the reference cannot be used
--   tip       (optional) f(settings) -> advice for the log, or nil
-- --------------------------------------------------------------------------

local KINDS = {
    image_source = {
        file_key = "file",
        exts = " .bmp .gif .jpeg .jpg .jxr .png .psd .tga .webp ",
    },
    ffmpeg_source = {   -- Media source (videos)
        file_key = "local_file",
        exts = " .avi .flv .gif .m4v .mkv .mov .mp4 .mpeg .mpg .mxf .ts .webm .wmv "
               .. ".aac .flac .m4a .mp3 .ogg .wav ",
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

-- Scene the hotkeys act on: the one in the preview or, outside Studio Mode, the selected
-- one (with a reference; the caller releases it) or nil
local function target_scene()
    if obs.obs_frontend_preview_program_mode_active() then
        return obs.obs_frontend_get_current_preview_scene()
    end
    return obs.obs_frontend_get_current_scene()
end

-- Name of the source, which is released ("" if nil)
local function take_name(src)
    if not src then return "" end
    local name = obs.obs_source_get_name(src)
    obs.obs_source_release(src)
    return name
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

-- "01 - talk (REF)" -> "talk", 2 (text and number of digits); "01 - (REF)" and
-- "01 (REF)" -> "", 2; names outside the pattern -> nil
local function parse_reference(name)
    local digits, text = unmarked(name):match("^%s*(0*1)%s*%-%s*(.-)%s*%([Rr][Ee][Ff]%)%s*$")
    if not digits then
        digits, text = unmarked(name):match("^%s*(0*1)%s*%([Rr][Ee][Ff]%)%s*$"), ""
    end
    if not digits then return nil end
    return text, #digits
end

-- Private settings of a source: saved in the collection, invisible to the user, and
-- they survive renames. Values are strings, whole numbers or booleans.
local PRIVATE_SETTERS = { string = "obs_data_set_string", number = "obs_data_set_int",
                          boolean = "obs_data_set_bool" }

local function set_private(src, values)
    local ps = obs.obs_source_get_private_settings(src)
    for key, value in pairs(values) do obs[PRIVATE_SETTERS[type(value)]](ps, key, value) end
    obs.obs_data_release(ps)
end

-- Value of a private setting, read by `getter` (default: a string). Without the setting:
-- "", 0 or false.
local function get_private(src, key, getter)
    local ps = obs.obs_source_get_private_settings(src)
    local value = (getter or obs.obs_data_get_string)(ps, key)
    obs.obs_data_release(ps)
    return value
end

-- Mark on the sources created by sequence-to-sources.lua: the name of their reference.
-- sequence-to-scenes.lua also reads it, not to copy those sources to its scenes.
local SOURCES_KEY = "sequence_to_sources_reference"

-- The base scene and the reference may show the description of the first file in their
-- names ("Talk" -> "Talk - Opening"). The name the user gave is kept in the private
-- settings, which both sequence scripts read.
local GIVEN_KEY, SHOWN_KEY = "sequence_given_name", "sequence_shown_name"

-- The given name with the description of the first file (nil: the given name itself):
--   "Talk"        -> "Talk - Opening"
--   "1 - x (REF)" -> "1 - Opening - x (REF)"
--   "1 - (REF)"   -> "1 - Opening (REF)"
local function with_description(given, description)
    if not description then return given end
    local text = parse_reference(given)
    if not text then return given .. " - " .. description end
    local number, mark = given:match("^%s*(%d+)"), given:match("%b()%s*$")
    if text ~= "" then description = description .. " - " .. text end
    return number .. " - " .. description .. " " .. mark
end

-- The user renamed a source from `shown` (= with_description(given, ...)) to `name`: the
-- new given name is `name` without the description, if it is still there.
--   "Talk - Opening"        -> "Event - Opening"       gives "Event"
--   "Talk - Opening"        -> "Talk - Start"          gives "Talk"
--   "1 - Opening - x (REF)" -> "1 - Opening - y (REF)" gives "1 - y (REF)"
local function without_description(name, given, shown)
    local given_text, shown_text = parse_reference(given), parse_reference(shown)
    if not (given_text and shown_text) then   -- a base scene
        local start, ending = given .. " - ", shown:sub(#given + 1)
        if name:sub(1, #start) == start then return given end
        if #name > #ending and name:sub(-#ending) == ending then
            return name:sub(1, -#ending - 1)
        end
        return name
    end
    local text, width = parse_reference(name)
    if not text then return name end
    local description = given_text == "" and shown_text or shown_text:sub(1, -#given_text - 4)
    local number = string.format("%0" .. width .. "d - ", 1)
    if text == description then return number .. "(REF)" end
    local start = description .. " - "
    if text:sub(1, #start) ~= start then return name end
    return number .. text:sub(#start + 1) .. " (REF)"
end

-- Name the user gave to the source, without a mark. `name` (optional): use this one
-- instead of its current name
local function given_name(src, name)
    name = name or unmarked(obs.obs_source_get_name(src))
    local given, shown = get_private(src, GIVEN_KEY), get_private(src, SHOWN_KEY)
    if given == "" then return name end
    if name == shown then return given end
    return without_description(name, given, shown)
end

-- Renames the source to `name`, keeping the given one. Returns the name it had.
local function show_name(src, name)
    local old, given = unmarked(obs.obs_source_get_name(src)), given_name(src)
    if name == given then given = "" end   -- back to the given name: nothing to keep
    if name ~= old then
        local before = renaming
        renaming = true
        obs.obs_source_set_name(src, name)
        renaming = before
    end
    set_private(src, { [GIVEN_KEY] = given, [SHOWN_KEY] = given ~= "" and name or "" })
    return old
end

-- Fails if two of `names` (a list) are the same or if one of them is taken by something
-- else in OBS, which would create "<name> 2". `going` = { [name] = true } of the ones
-- that will be free by then.
local function check_new_names(names, going)
    local seen, repeated, taken = {}, {}, {}
    for _, name in ipairs(names) do
        if seen[name] == 1 then repeated[#repeated + 1] = name end
        seen[name] = (seen[name] or 0) + 1
        local src = seen[name] == 1 and not going[name] and obs.obs_get_source_by_name(name)
        if src then
            taken[#taken + 1] = name
            obs.obs_source_release(src)
        end
    end
    if #repeated > 0 then fail(MSG.repeated_names:format(table.concat(repeated, ", "))) end
    if #taken > 0 then fail(MSG.names_taken:format(table.concat(taken, ", "))) end
end

-- In the name of the items created without a file: at the end of a scene's, after the
-- number in a source's
local PROBLEM_MARK = " 🚨🚨🚨"

local function base_name(path)
    return path:match("([^/\\]+)$") or path
end

local function split_ext(base)
    local stem, ext = base:match("^(.*)(%.[^%.]+)$")
    return stem or base, ext or ""
end

local MAX_MISSING = 50   -- more gaps than this = stray file in the folder

-- "03 - Kids team" -> 3, "Kids team"; "03" -> 3; other names -> nil
local function parse_described(stem)
    local digits, description = stem:match("^(%d+)[%s%._%-]+(.-)%s*$")
    if description and description ~= "" then return tonumber(digits), description end
    return tonumber(stem:match("^%d+$") or "")
end

-- Without a letter it is not a description (e.g. 20251221_153000.jpg)
local function has_letter(text)
    return text ~= nil and text:find("[^%d%s%p]") ~= nil
end

local function file_names(folder)
    local dir = obs.os_opendir(folder)
    if not dir then fail(MSG.missing_folder:format(folder)) end
    local names = {}
    local entry = obs.os_readdir(dir)
    while entry do
        if not entry.directory then names[#names + 1] = entry.d_name end
        entry = obs.os_readdir(dir)
    end
    obs.os_closedir(dir)
    return names
end

-- Groups the files by their number, starting from `base`:
--   { base, found = { [k] = { names with that number } }, last = last k,
--     distinct = how many different k }
-- number_of(name) -> number of the file, or nil if it is not part of the sequence
local function group_by_number(names, base, number_of)
    local group = { base = base, found = {}, last = 0, distinct = 0 }
    for _, name in ipairs(names) do
        local number = number_of(name)
        if number and number >= base then
            local k = number - base + 1
            if not group.found[k] then
                group.found[k] = {}
                group.distinct = group.distinct + 1
            end
            table.insert(group.found[k], name)
            group.last = math.max(group.last, k)
        end
    end
    return group
end

-- Files like Slide1.JPG, or nil if the reference's name does not end in a number.
-- Space, "-" or "_" before the number are optional: Slide1 = Slide 1 = Slide-1.
local function numbered_at_end(names, stem, ext)
    local prefix, number = stem:match("^(.-)[%s_%-]*(%d+)$")
    if not prefix then return nil end
    -- Except after a digit, where a separator is needed: "Day1-1" -> not "Day12"
    local separator = "[%s_%-]" .. (prefix:find("%d$") and "+" or "*")
    local pattern = "^" .. escape_pattern(prefix:lower()) .. separator .. "(%d+)"
                    .. escape_pattern(ext) .. "$"
    return group_by_number(names, tonumber(number), function(name)
        return tonumber(name:lower():match(pattern) or "")
    end)
end

-- Files like "1 - Opening.mp4", or nil if the reference's name is not one.
-- accepts(name): is the file of the type of the sequence?
local function numbered_at_start(names, stem, accepts)
    local base, description = parse_described(stem)
    if not has_letter(description) then return nil end
    return group_by_number(names, base, function(name)
        return accepts(name) and parse_described((split_ext(name))) or nil
    end)
end

-- Text for the log with the files numbered at the start that are not in `group`, or nil
local function left_out(names, group, accepts)
    local taken, others = {}, {}
    for _, same_number in pairs(group.found) do
        for _, name in ipairs(same_number) do taken[name] = true end
    end
    for _, name in ipairs(names) do
        local _, description = parse_described((split_ext(name)))
        if not taken[name] and accepts(name) and has_letter(description) then
            others[#others + 1] = name
        end
    end
    if #others == 0 then return nil end
    table.sort(others)
    local list = table.concat(others, ", ", 1, math.min(#others, 5))
    return MSG.left_out:format(#others > 5 and list .. ", …" or list)
end

-- From the file and the kind of the reference, returns a table with:
--   files         { [1] = path, [2] = path, ... } with no gaps; "" = item without a file
--   problems      { [k] = reason } of the items left without a file
--   base          number of the reference file, which is the starting point:
--       Slide1.JPG      (base 1): item 1 = Slide1,   item 2 = Slide2,   ...
--       foobar-2.jpg    (base 2): item 1 = foobar-2, item 2 = foobar-3, ...
--       1 - Opening.mp4 (base 1): item 2 = "2 - Kids.mp4", item 3 = "3 - Teens.mov", ...
--   described     the number is at the start of the names, as in the last example
--   descriptions  { [k] = "Kids" }, only if described; the item may not have one
--   left_out      warning for the log, or nil
-- Files numbered below the base are ignored (e.g. foobar-1.jpg).
-- "1 - Camp 2026.mp4" fits both patterns: the number at the end wins, unless no other
-- file follows it. Leaving files out in silence would hide a mistake (two files with the
-- same number at the start), so left_out reports them.
-- When in doubt the item is left without a file, instead of guessing:
--   - repeated number (Slide8.JPG and Slide08.JPG);
--   - number missing in the middle of the sequence (14 exists, but not 13).
local function list_files(ref_file, kind)
    local folder = ref_file:match("^(.*)[/\\][^/\\]+$")
    local stem, ext = split_ext(base_name(ref_file))
    ext = ext:lower()
    if not folder then fail(MSG.bad_reference_file:format(ref_file)) end

    local function accepts(name)
        local _, e = split_ext(name)
        e = e:lower()
        return e == ext or kind.exts:find(" " .. e .. " ", 1, true) ~= nil
    end
    local names = file_names(folder)
    local group, described = numbered_at_end(names, stem, ext), false
    local at_start = numbered_at_start(names, stem, accepts)
    if at_start and (not group or (group.last <= 1 and at_start.last > 1)) then
        group, described = at_start, true
    end
    if not group then fail(MSG.bad_reference_file:format(ref_file)) end
    local found, last, base = group.found, group.last, group.base

    -- Safety: without the reference file itself (empty folder, files not copied
    -- yet, wrong path), nothing is touched.
    if not found[1] then
        fail(MSG.reference_not_in_folder:format(base_name(ref_file)))
    end

    -- Safety: with purely numeric names (1.jpg, 2.jpg), a stray 20251221.jpg in
    -- the folder would become a sequence of millions of items.
    if last - group.distinct > MAX_MISSING then
        fail(MSG.numbering_gap:format(found[last][1]))
    end

    local files, problems, descriptions = { ref_file }, {}, {}   -- item 1 is the reference
    for k = 2, last do
        local same_number = found[k]
        if not same_number then
            files[k] = ""
            problems[k] = MSG.missing_number:format(k + base - 1)
        elseif #same_number > 1 then
            table.sort(same_number)
            files[k] = ""
            problems[k] = MSG.same_number:format(table.concat(same_number, ", "))
        else
            files[k] = folder .. "/" .. same_number[1]
        end
    end
    if described then
        for k, file in ipairs(files) do
            local _, description = parse_described((split_ext(base_name(file))))
            descriptions[k] = description
        end
    end
    return { files = files, problems = problems, base = base, described = described,
             descriptions = descriptions,
             left_out = at_start and not described and left_out(names, group, accepts) or nil }
end

-- Logs the result of generating a sequence: `msg` with how many items have no file, and
-- the warnings about its files (see list_files) and its reference (see read_reference)
local function log_result(context, msg, list, tip)
    local without_file = 0
    for _ in pairs(list.problems) do without_file = without_file + 1 end
    if without_file > 0 then msg = msg .. MSG.summary_no_file:format(without_file) end
    log(without_file > 0 and obs.LOG_WARNING or obs.LOG_INFO, context, msg .. ".")
    if list.left_out then log(obs.LOG_WARNING, context, list.left_out) end
    if tip then log(obs.LOG_INFO, context, tip) end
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

-- Trail of the last items shown, per sequence, and the marks to put on the names. Each
-- script finds out what is in Program and changes the names; only the functions of `trail`
-- touch what is kept here.
local TRAIL_KEY = "trail"   -- option in the settings
local trail = {}
do
    local shown = {}      -- [sequence] = names shown, from the last to the oldest
    local seen = nil      -- what the last check saw in Program; nil = check again
    -- Renaming can only be done on the UI thread: the OBS source list changes the row's
    -- text on the thread of whoever renamed, and outside the UI that leaves old names on
    -- screen or crashes OBS. The timer runs on another thread, so it only stores here the
    -- marks to apply and asks OBS to save; OBS calls script_save on the UI thread, and that
    -- is where the names change. (Each changed name would make OBS save the collection
    -- anyway.)
    local requested = nil   -- { [name] = mark } or nil

    -- Something changed besides Program: the next check looks at everything again
    function trail.recheck() seen = nil end

    -- Forgets the items shown. May come from the hotkey thread: whoever touches the names
    -- is the next check, which keeps marked only what is on air.
    function trail.clear() shown, seen = {}, nil end

    -- The same, of one sequence
    function trail.forget(sequence) shown[sequence], seen = nil, nil end

    -- A source or scene changed its name in OBS: the trail follows
    function trail.rename(old, new)
        if shown[old] then shown[new], shown[old] = shown[old], nil end
        for _, names in pairs(shown) do
            for i, name in ipairs(names) do
                if name == old then names[i] = new end
            end
        end
    end

    -- `names` (a list) are in Program; owners = { [name] = its sequence }. Only the
    -- sequences in Program keep their trail, or all of them if there is none.
    -- Returns the marks, { [name] = mark }.
    function trail.show(names, owners)
        local on_air, kept = {}, {}
        for _, name in ipairs(names) do
            on_air[name] = true
            if owners[name] then kept[owners[name]] = shown[owners[name]] or {} end
        end
        if next(kept) then shown = kept end
        for _, name in ipairs(names) do
            if owners[name] then   -- goes to the start, without repeating
                local new = { name }
                for _, previous in ipairs(shown[owners[name]]) do
                    if previous ~= name and #new < #TRAIL_MARKS then new[#new + 1] = previous end
                end
                shown[owners[name]] = new
            end
        end
        local marks = {}
        for _, items in pairs(shown) do
            for i, name in ipairs(items) do
                marks[name] = on_air[name] and MARK_ON_AIR or TRAIL_MARKS[i]
            end
        end
        return marks
    end

    -- Is `now` (what the check sees in Program, in each script's own form) different from
    -- the last time? If not, insists on the request OBS may not have served yet.
    function trail.changed(now)
        if now ~= seen then return true end
        if requested then obs.obs_frontend_save() end   -- does not wait
        return false
    end

    -- End of a check that saw `now`: requests `marks` (nil: no name to change)
    function trail.request(now, marks)
        seen, requested = now, marks or requested
        if marks then obs.obs_frontend_save() end   -- does not wait
    end

    -- The requested marks, which leave the queue, or nil
    function trail.take()
        local marks = requested
        requested = nil
        return marks
    end

    -- Drops the request: the names are about to change, and the next check starts over
    function trail.cancel() requested, seen = nil, nil end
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

-- How the items of files named "<number> - <description>" are called; the others only
-- have the number
local FORMAT_KEY = "name_format"
local FORMAT_FULL, FORMAT_NUMBER, FORMAT_DESCRIPTION = "full", "number", "label"

-- Name of an item with a description. `full`: the name in the format FORMAT_FULL
local function described_name(number, description, full)
    if cfg.name_format == FORMAT_NUMBER then return number .. " - " .. description end
    if cfg.name_format == FORMAT_DESCRIPTION then return description end
    return full
end

-- add_own(format) (optional): adds the formats that only this script has
local function draw_format_option(format, add_own)
    obs.obs_property_set_description(format, MSG.format_label)
    obs.obs_property_list_clear(format)
    obs.obs_property_list_add_string(format, MSG.format_full, FORMAT_FULL)
    if add_own then add_own(format) end
    obs.obs_property_list_add_string(format, MSG.format_number, FORMAT_NUMBER)
    obs.obs_property_list_add_string(format, MSG.format_name, FORMAT_DESCRIPTION)
end

local function add_format_option(props, add_own)
    draw_format_option(obs.obs_properties_add_list(props, FORMAT_KEY, "",
        obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING), add_own)
    redraw_with(FORMAT_KEY, function(format) draw_format_option(format, add_own) end)
end

-- The hotkey runs outside the UI thread, and scenes and sources can only be created,
-- deleted and renamed on it. So the hotkey only stores the action and asks OBS to
-- save; OBS calls script_save on the UI thread, which takes the action and runs it
-- (like the trail marks).
local pending_action = nil   -- { action, all } or nil

-- What a hotkey does (see register_hotkeys) to request an action: "generate" or "delete";
-- all: on everything listed, not only the preview scene
local function requests(action, all)
    return function()
        pending_action = { action = action, all = all }
        obs.obs_frontend_save()   -- does not wait
    end
end

-- The requested action, which leaves the queue, and its `all`; or nil
local function take_action()
    local request = pending_action
    pending_action = nil
    if request then return request.action, request.all end
end

-- --------------------------------------------------------------------------
-- Script life cycle: the part that is the same in both
-- --------------------------------------------------------------------------

function script_description()
    return MSG.description .. "<br><small>" .. MSG.version:format(VERSION) .. "</small>"
end

local function set_common_defaults(settings)
    obs.obs_data_set_default_bool(settings, TRAIL_KEY, true)
    obs.obs_data_set_default_string(settings, FORMAT_KEY, FORMAT_FULL)
    obs.obs_data_set_default_string(settings, LANGUAGE_KEY, "auto")
    set_language(obs.obs_data_get_string(settings, LANGUAGE_KEY))
end

-- Applies the options that both scripts have, and fixes the scene list, which each
-- script reads afterwards
local function apply_common_config(settings, hotkeys)
    set_language(obs.obs_data_get_string(settings, LANGUAGE_KEY))
    relabel_hotkeys(hotkeys)
    fix_list(settings)
    cfg.trail = obs.obs_data_get_bool(settings, TRAIL_KEY)
    cfg.name_format = obs.obs_data_get_string(settings, FORMAT_KEY)
    if not cfg.trail then trail.clear() end
    trail.recheck()   -- the list or the options may have changed
end

-- true while switching collections and when closing OBS: the scenes come and go, and the
-- script must not react. Each script sets it in its on_event.
local paused = false

-- Is OBS about to remove all scenes (another collection, or closing)?
local function is_leaving_collection(event)
    return event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGING
        or event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CLEANUP
        or event == obs.OBS_FRONTEND_EVENT_EXIT
        or event == obs.OBS_FRONTEND_EVENT_SCRIPTING_SHUTDOWN
end

local function is_collection_ready(event)
    return event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGED
        or event == obs.OBS_FRONTEND_EVENT_FINISHED_LOADING
end
