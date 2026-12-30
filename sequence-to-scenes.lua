--[[
sequence-to-scenes.lua  -  Script for OBS Studio 30+ (Tools > Scripts)
Lua is built into OBS: nothing to install (Windows, Linux, macOS).

Manages SEQUENCES of numbered scenes (talk slides, announcements, ...), each one
defined by a base scene with a reference item. The base scene's name
is free: "Talk" generates "Talk 2", "Talk 3"... If it already ends in the
number 1, numbering continues from there: "Talk 1" also generates "Talk 2"...
The base scene is item 1 of the sequence: it shows the first file, and the other
scenes are copies of it. The names of the created scenes start with a dot
("· Talk 2"), unless the option is turned off; the examples here leave it out.

For each sequence:
  1. The base scene has an Image or Media source named in the pattern
         1 - <text> (REF)      e.g. "1 - news (REF)", "01 - talk (REF)"
     pointing to the first file (e.g. D:/Talks/Slide1.JPG). It is the
     REFERENCE; the other sources in the scene are part of the layout. The
     text may be left out: "1 - (REF)". The same pattern is used by
     sequence-to-sources.lua, so one source scene works for both. The
     reference also sets the leading zeros of the scenes: with "01 - ..."
     come "Talk 02", "Talk 03"... It may sit loose
     in the scene or inside an OBS group; then each generated scene gets
     its own copy of the group ("Slides 2", "Slides 3"...).
  2. The script finds the folder and the file name pattern from that file
     (Slide1.JPG -> Slide2.JPG, Slide3.JPG, ...). The base scene's file number
     is the starting point: if the base scene uses foobar-2.jpg, scene 02 gets
     foobar-3.jpg, scene 03 gets foobar-4.jpg, and foobar-1.jpg is ignored.
     The number may also be at the start (1 - Opening.mp4, 2 - Interview.mov):
     the rest of the name then goes into the scene's name, in the format chosen
     on the screen ("Talk 02 - Interview"), and the base scene shows its own
     ("Talk - Opening") until the created scenes are deleted.
     If the base scene's file is not in the folder, or more than 50 numbers
     are missing (a stray 20251221.jpg among 1.jpg, 2.jpg...), the sequence
     is not changed.
     When in doubt the scene is created WITHOUT a file, with " 🚨🚨🚨" at the
     end of its name (e.g. "Slide 08 🚨🚨🚨") and a warning in the log,
     instead of guessing: repeated number (foobar-8.jpg and foobar-08.jpg) or
     a number missing in the middle (foobar-14.jpg exists, foobar-13.jpg does
     not). Once the folder is fixed, the next Generate recreates the scene
     without the mark.
  3. Each run deletes all scenes 02..N of the sequence and recreates one per
     file, duplicating the base scene (e.g. before 15 items, now 19: deletes
     02..15 and creates 02..19). Layout changes in the base scene always apply.
     Only scenes created by the script are touched: the item of each one carries
     an invisible mark that tells its sequence, even if the scene is renamed. A
     copy of it made in OBS belongs to the user. If another scene has the
     sequence's name, if a name to create is taken, or if a created scene is
     inside another scene, the sequence is not changed. Hotkeys or transitions
     set directly on a scene 02+ are lost on every run.
  4. New scenes are copies of the base scene with the item replaced, keeping
     position, size, crop, filters, visibility and layer order. The other
     elements (camera, logo...) stay the SAME sources. Only the other items
     of the reference's sequence, if they exist in the base scene, are not
     copied: "2 - <text>", "3 - <text>"... and the sources created by
     sequence-to-sources.lua, whatever their names.
  5. Each new scene goes right below the previous one in the scene list
     (OBS 30+ inserts new scenes below the selected scene). Since everything
     is recreated, scenes dragged out of order go back in place.
  6. Renaming a base scene in OBS updates the list by itself and takes
     scenes 02+ along (e.g. "Slide 01" -> "Talk 01" renames "Slide 02" to
     "Talk 02" etc.), except the ones the user renamed.

Trail (on by default; turned off on the script screen): the last three scenes
shown of the sequence get a mark at the end of their names. Only one sequence at
a time has a trail: showing a scene of another sequence removes the marks of the
previous one. A sequence with no generated scenes is not marked.
    Talk 11  •      third to last
    Talk 12  ●      second to last
    Talk 13  🔴     in Program now (⭕ = was the last one, but is not on air)
The "Clear trail" button and hotkey remove the marks; if a scene of the sequence
is on air, it stays marked. The trail also restarts when the scenes are
recreated, when the option is turned off and when OBS is reopened. The script
ignores the marks when comparing names, but outside programs that switch scenes
by name (e.g. Stream Deck) may not find a marked scene.

The "Delete created scenes" button removes scenes 02+ of all listed sequences,
without recreating them. The same protections apply: only scenes created by the
script, and no sequence with a scene 02+ on air (the base scene may be on air).

Hotkeys (Settings > Hotkeys, filter "Sequence to Scenes"): generate scenes, delete
created scenes and clear trail. No key is set by default. Generate and Delete have two
hotkeys each: one acts on the sequence of the preview scene (its base scene or a scene
generated from it; outside Studio Mode, Delete uses the selected scene), the other on
all listed sequences, like the buttons. The same protections apply.

Hotkeys to put a scene straight into Program are a separate script, Direct to
Program: https://github.com/rdemetrescu/direct-to-program-for-obs

Requirements: OBS 30+ and Studio Mode on (the script uses the preview to place
the scenes, without touching what is on air).
]]

local obs = obslua
local VERSION = "dev"   -- set by the release build from the tag (v1.2.0 -> "1.2.0")

local ITEM_SUFFIX = " · item"
local PRIVATE_KEY = "sequence_to_scenes"  -- (invisible) mark on items created by the script
-- What the mark says about the scene the item was created for (see created_data)
local DATA = {}
for _, field in ipairs({ "uuid", "number", "name", "base_uuid", "base_given", "base_shown" }) do
    DATA[field] = PRIVATE_KEY .. "_" .. field
end

-- sequences = list of { base_scene, width }; the width comes from the reference
local cfg = { sequences = {}, trail = false, name_format = "full", dot = false }
local LIST_KEY = "sequences"   -- scene list in the settings
local FORMAT_SCENE = "scene"   -- name format that only this script has
local DOT_KEY = "dot"          -- option to put DOT before the names of the created scenes
local DOT = "· "
local config = nil             -- script settings (kept in script_load)
local renaming = false         -- avoids reacting to renames made by the script itself

-- >>> BEGIN locale/*.ini (generated by tools/sync.py: edit there, not here)
-- Texts of the interface and of the log, per language (from locale/*.ini). The
-- first locale fills in what another lacks; MSG holds the ones of the chosen
-- language (see set_language).
local LOCALES = { "en-US", "pt-BR" }
local TEXTS = {}
TEXTS["en-US"] = {
    language_name = "English",
    language_label = "Language / Idioma",
    language_auto = "Automatic (OBS: %s)",
    version = "Version %s",
    scene_missing_one = "⚠️ Scene not found: ",
    scene_missing_many = "⚠️ Scenes not found: ",
    scene_missing_hint = ". Check accents, upper/lower case and spaces.",
    duplicate_removed = "⚠️ Already in the list, removed the duplicate: ",
    rename_error = "Error while handling a rename: %s",
    bad_reference_file = "Invalid reference file: '%s'",
    missing_folder = "Folder does not exist: '%s'",
    reference_not_in_folder = "The reference file is not in the folder: '%s'. Nothing was changed.",
    numbering_gap = "The numbering jumps too far up to '%s'. Remove from the folder the file that "
        .. "is not part of the sequence. Nothing was changed.",
    left_out = "The number at the end of the file names was used. These files, with the number at "
        .. "the start, were left out: %s.",
    missing_number = "file no. %d is missing",
    same_number = "files with the same number: %s",
    trail_option_long = "🔴 in Program now; ⭕ was the last one, but is not on air; ● second to "
        .. "last; • third to last",
    unexpected = "Unexpected error: %s",
    media_not_local = "The reference is a Media source without a local file. Check \"Local File\" "
        .. "in its properties.",
    media_tip = "Tip: check \"Close file when inactive\" in the reference's properties, so that "
        .. "the hidden videos do not keep their files open. The copies get the reference's "
        .. "settings.",
    clear_button = "🧹  Clear trail",
    names_taken = "A scene or source already exists with the name of: %s. Rename or delete it. "
        .. "Nothing was changed in this sequence.",
    no_file = "'%s' was created without a file: %s.",
    not_created = "OBS did not create the source '%s'.",
    repeated_names = "More than one item would be called: %s. Rename the files or choose another "
        .. "name format. Nothing was changed in this sequence.",
    format_label = "Names when the files start with a number",
    format_number = "02 - file name",
    format_name = "file name",
    summary_no_file = " (%d without a file)",
    no_reference = "No reference in the base scene. Rename the source of the first item to the "
        .. "pattern '1 - text (REF)' (e.g. '01 - slides (REF)').",
    many_references = "There is more than one reference in the base scene: %s. Leave only one "
        .. "with (REF) in the name.",
    reference_gone = "Source '%s' vanished from the copy of the base scene.",
    on_air = "'%s' is on air. Put scene 1 (the base scene) or another scene in Program and try "
        .. "again.",
    foreign_scenes = "These scenes have the sequence's name but were not created by this script: "
        .. "%s. Rename or delete them. Nothing was changed in this sequence.",
    scene_inside = "The scene '%s', created by this script, is inside the scene '%s' and would "
        .. "vanish from there. Remove it from that scene. Nothing was changed in this sequence.",
    summary = "%d items: %d scenes removed, %d created",
    base_missing = "Base scene not found.",
    generate_hotkey = "Sequence to Scenes: generate scenes (preview scene's sequence)",
    generate_all_hotkey = "Sequence to Scenes: generate scenes (all listed sequences)",
    delete_hotkey = "Sequence to Scenes: delete created scenes (preview scene's sequence)",
    delete_all_hotkey = "Sequence to Scenes: delete created scenes (all listed sequences)",
    clear_hotkey = "Sequence to Scenes: clear trail",
    not_focused = "The preview scene is not part of any listed sequence: nothing was done.",
    format_full = "Scene 02 - file name",
    format_scene = "Scene - file name",
    dot_option = "Start the names of the created scenes with a dot (·)",
    no_sequences = "No sequence configured.",
    need_studio = "Turn on Studio Mode before generating.",
    same_prefix = "Sequences with the same prefix: %s. Nothing was changed in them.",
    orphans = "%d item source(s) without a scene deleted.",
    on_air_delete = "'%s' is on air. Put scene 1 (the base scene) or another scene in Program and "
        .. "try again. Nothing was deleted in this sequence.",
    deleted = "%d scenes deleted.",
    not_renamed = "Did not rename '%s': '%s' already exists.",
    renamed = "Renamed in OBS: '%s' -> '%s'. Sequence list updated.",
    description = "<b>Sequence to Scenes</b><br>Creates one scene per numbered file in a folder, "
        .. "from a base scene.<br>Requires OBS 30+ and <b>Studio Mode</b>. Back up your scene "
        .. "collection before the first use.",
    trail_warning = "The marks change the scene names. If you use<br><b>Stream Deck</b> or "
        .. "another program that switches<br>scenes by name, <b>uncheck</b> the option above.",
    usage = "In the base scene, give the source of the first item a name in the pattern <b>1 - "
        .. "text (REF)</b> or <b>01 - text (REF)</b>. It may point to any numbered file (e.g. "
        .. "Slide5.JPG or 5 - Opening.mp4): the sequence starts from it. Add the scene name to "
        .. "the list below with the <b>+</b> button and click <b>Generate</b>. Scenes from 2 on "
        .. "are deleted and recreated every time, right below the base scene.",
    list_label = "Base scenes (type the scene name)",
    trail_option = "Mark the last scenes shown in their names (🔴 ⭕ ● •)",
    understood = "Got it",
    generate_button = "✨  Generate all scenes of the sequences",
    delete_button = "❌  Delete created scenes (from 2 on)",
}
TEXTS["pt-BR"] = {
    language_name = "Português (Brasil)",
    language_label = "Language / Idioma",
    language_auto = "Automático (OBS: %s)",
    version = "Versão %s",
    scene_missing_one = "⚠️ Cena não encontrada: ",
    scene_missing_many = "⚠️ Cenas não encontradas: ",
    scene_missing_hint = ". Confira acentos, maiúsculas/minúsculas e espaços.",
    duplicate_removed = "⚠️ Já estava na lista, a repetida foi removida: ",
    rename_error = "Erro ao tratar uma renomeação: %s",
    bad_reference_file = "Arquivo da referência inválido: '%s'",
    missing_folder = "A pasta não existe: '%s'",
    reference_not_in_folder = "O arquivo da referência não está na pasta: '%s'. Nada foi alterado.",
    numbering_gap = "A numeração salta demais até '%s'. Tire da pasta o arquivo que não faz parte "
        .. "da sequência. Nada foi alterado.",
    left_out = "Foi usado o número do fim do nome dos arquivos. Estes, com o número no começo, "
        .. "ficaram de fora: %s.",
    missing_number = "falta o arquivo nº %d",
    same_number = "arquivos com o mesmo número: %s",
    trail_option_long = "🔴 no Programa agora; ⭕ foi o último, mas não está no ar; ● penúltimo; • "
        .. "antepenúltimo",
    unexpected = "Erro inesperado: %s",
    media_not_local = "A referência é uma fonte de Mídia sem arquivo local. Marque \"Arquivo "
        .. "local\" nas propriedades dela.",
    media_tip = "Dica: marque \"Fechar arquivo quando inativo\" nas propriedades da referência, "
        .. "para que os vídeos ocultos não mantenham os arquivos abertos. As cópias recebem as "
        .. "configurações da referência.",
    clear_button = "🧹  Limpar rastro",
    names_taken = "Já existe uma cena ou fonte com o nome de: %s. Renomeie ou apague. Nada foi "
        .. "alterado nesta sequência.",
    no_file = "'%s' foi criada sem arquivo: %s.",
    not_created = "O OBS não criou a fonte '%s'.",
    repeated_names = "Mais de um item teria o nome: %s. Renomeie os arquivos ou escolha outro "
        .. "formato de nome. Nada foi alterado nesta sequência.",
    format_label = "Nomes quando os arquivos começam com número",
    format_number = "02 - nome do arquivo",
    format_name = "nome do arquivo",
    summary_no_file = " (%d sem arquivo)",
    no_reference = "Nenhuma referência na cena base. Renomeie a fonte do primeiro item para o "
        .. "padrão '1 - texto (REF)' (ex.: '01 - slides (REF)').",
    many_references = "Há mais de uma referência na cena base: %s. Deixe só uma com (REF) no nome.",
    reference_gone = "A fonte '%s' sumiu da cópia da cena base.",
    on_air = "'%s' está no ar. Ponha a cena 1 (a cena base) ou outra cena no Programa e tente de "
        .. "novo.",
    foreign_scenes = "Estas cenas têm o nome da sequência, mas não foram criadas por este script: "
        .. "%s. Renomeie ou apague essas cenas. Nada foi alterado nesta sequência.",
    scene_inside = "A cena '%s', criada por este script, está dentro da cena '%s' e sumiria de "
        .. "lá. Tire a cena de lá. Nada foi alterado nesta sequência.",
    summary = "%d itens: %d cenas removidas, %d criadas",
    base_missing = "Cena base não encontrada.",
    generate_hotkey = "Sequence to Scenes: gerar cenas (sequência da pré-visualização)",
    generate_all_hotkey = "Sequence to Scenes: gerar cenas (todas as sequências da lista)",
    delete_hotkey = "Sequence to Scenes: apagar cenas criadas (sequência da pré-visualização)",
    delete_all_hotkey = "Sequence to Scenes: apagar cenas criadas (todas as sequências da lista)",
    clear_hotkey = "Sequence to Scenes: limpar rastro",
    not_focused = "A cena da pré-visualização não faz parte de nenhuma sequência da lista: nada "
        .. "foi feito.",
    format_full = "Cena 02 - nome do arquivo",
    format_scene = "Cena - nome do arquivo",
    dot_option = "Começar o nome das cenas geradas com um ponto (·)",
    no_sequences = "Nenhuma sequência configurada.",
    need_studio = "Ligue o Modo estúdio antes de gerar.",
    same_prefix = "Sequências com o mesmo prefixo: %s. Nada foi alterado nelas.",
    orphans = "%d fonte(s) de item sem cena apagada(s).",
    on_air_delete = "'%s' está no ar. Ponha a cena 1 (a cena base) ou outra cena no Programa e "
        .. "tente de novo. Nada foi apagado nesta sequência.",
    deleted = "%d cenas apagadas.",
    not_renamed = "Não renomeei '%s': '%s' já existe.",
    renamed = "Renomeada no OBS: '%s' -> '%s'. Lista de sequências atualizada.",
    description = "<b>Sequence to Scenes</b><br>Cria uma cena por arquivo numerado de uma pasta, "
        .. "a partir de uma cena base.<br>Requer OBS 30+ e o <b>Modo estúdio</b>. Faça um backup "
        .. "da coleção de cenas antes do primeiro uso.",
    trail_warning = "As marcas mudam os nomes das cenas. Se você usa<br>o <b>Stream Deck</b> ou "
        .. "outro programa que troca<br>cenas pelo nome, <b>desmarque</b> a opção acima.",
    usage = "Na cena base, dê à fonte do primeiro item um nome no padrão <b>1 - texto (REF)</b> "
        .. "ou <b>01 - texto (REF)</b>. Ela pode apontar para qualquer arquivo numerado (ex.: "
        .. "Slide5.JPG ou 5 - Abertura.mp4): a sequência começa nele. Acrescente o nome da cena à "
        .. "lista abaixo com o botão <b>+</b> e clique em <b>Gerar</b>. As cenas de 2 em diante "
        .. "são apagadas e recriadas a cada vez, logo abaixo da cena base.",
    list_label = "Cenas base (digite o nome da cena)",
    trail_option = "Marcar no nome as últimas cenas mostradas (🔴 ⭕ ● •)",
    understood = "Entendi",
    generate_button = "✨  Gerar todas as cenas das sequências",
    delete_button = "❌  Apagar cenas criadas (da 2 em diante)",
}
local MSG = {}
-- <<< END locale/*.ini

-- >>> BEGIN common/shared.lua (copied by tools/sync.py: edit it there, not here)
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
-- <<< END common/shared.lua

-- --------------------------------------------------------------------------
-- Sequence configuration
-- --------------------------------------------------------------------------

-- "Talk" and "Talk 1" -> prefix "Talk " (scenes "Talk 2", ...)
local function prefix_of(given)
    local prefix, digits = given:match("^(.-)(%d+)$")
    if not prefix or prefix == "" or tonumber(digits) ~= 1 then prefix = given .. " " end
    return prefix
end

-- Start of the names without a number: "Talk 01" (prefix "Talk ") -> "Talk - "
local function unnumbered_prefix(prefix)
    local text = prefix:match("^(.-)[%s_%-]*$")
    return (text ~= "" and text or prefix) .. " - "
end

-- The base scene of the sequence: { given = name the user gave, prefix, uuid }. If it no
-- longer exists there is no uuid, and the name is the one in the list.
local function base_of(seq)
    local src = find_source(seq.base_scene)
    local base = { given = seq.base_scene }
    if src then
        if obs.obs_scene_from_source(src) then
            base.given = given_name(src)
            base.uuid = obs.obs_source_get_uuid(src)
        end
        obs.obs_source_release(src)
    end
    base.prefix = prefix_of(base.given)
    return base
end

-- Name of scene n of the sequence: "Talk 02" or, with the description of the file, in
-- the format chosen; with_mark = scene with a problem (no file)
local function scene_name(seq, prefix, n, with_mark, description)
    local number = string.format("%0" .. seq.width .. "d", n)
    local name = prefix .. number
    if description and cfg.name_format == FORMAT_SCENE then
        name = unnumbered_prefix(prefix) .. description
    elseif description then
        name = described_name(number, description, name .. " - " .. description)
    end
    if cfg.dot then name = DOT .. name end
    if with_mark then name = name .. PROBLEM_MARK end
    return name
end

local function has_problem_mark(name)
    return name:sub(-#PROBLEM_MARK) == PROBLEM_MARK
end

-- Item number (>= 2) in a name like the ones the script gives, or nil. Accepts:
--   - the problem mark at the end ("Slide 08 🚨🚨🚨" -> 8);
--   - the " 2", " 3"... OBS appends when the name already exists
--     ("Slide 08 🚨🚨🚨 2" -> 8), so that these leftovers are cleaned too.
local function scene_number(name, prefix)
    local pattern = "^" .. escape_pattern(prefix) .. "(%d+)$"
    local candidates = { name, name:match("^(.-) %d+$") }
    for _, c in ipairs(candidates) do
        if has_problem_mark(c) then c = c:sub(1, -#PROBLEM_MARK - 1) end
        local n = tonumber(c:match(pattern) or "")
        if n and n >= 2 then return n end
    end
    return nil
end

-- --------------------------------------------------------------------------
-- Finding the base scene and the files
-- --------------------------------------------------------------------------

-- Is the name another item of the same sequence? ("02 - talk", "08 🚨🚨🚨 - talk")
local function in_sequence(name, text)
    if text == "" then return false end
    name = unmarked(name)
    local tail = " - " .. text
    if name:sub(-#tail) ~= tail then return false end
    local number, rest = name:sub(1, -#tail - 1):match("^(%d+)(.*)$")
    return number ~= nil and tonumber(number) >= 2 and (rest == "" or rest == PROBLEM_MARK)
end

-- List of { name, text, width, kind, file, problem, tip } of the scene's references, loose
-- or inside a group
local function scene_references(scene)
    local refs = {}
    for_each_item_with_groups(scene, function(_, src, name)
        local text, width = parse_reference(given_name(src))
        if text and kind_of(src) then
            local file, problem, tip = read_reference(src)
            refs[#refs + 1] = { name = unmarked(name), text = text, width = width,
                                kind = kind_of(src), file = file, problem = problem,
                                tip = tip }
        end
    end)
    return refs
end

-- The reference of the base scene (there must be only one)
local function find_reference(scene)
    local refs = scene_references(scene)
    if #refs == 0 then fail(MSG.no_reference) end
    if #refs > 1 then
        local names = {}
        for i, ref in ipairs(refs) do names[i] = ref.name end
        fail(MSG.many_references:format(table.concat(names, ", ")))
    end
    return refs[1]
end

-- --------------------------------------------------------------------------
-- Reading the scene list
-- --------------------------------------------------------------------------

-- Scene names in the order they appear in the OBS list
local function scene_names()
    local names = {}
    for_each_scene(function(_, name) names[#names + 1] = name end)
    return names
end

-- --------------------------------------------------------------------------
-- Removal and creation
-- --------------------------------------------------------------------------

local function program_scene_name()
    return take_name(obs.obs_frontend_get_current_scene())
end

-- Name of a scene's item source: "<scene> · item <file number>"
-- e.g. "News 04 · item 5" (scene 04 shows file ...5.jpg)
local function item_name(scene_name_, file_num)
    return scene_name_ .. ITEM_SUFFIX .. " " .. file_num
end

-- Marks the source as created by the script, in the private settings (which OBS
-- saves in the collection, but does not show the user). The mark survives renames
-- of the scene and of the source.
local function mark_as_ours(src)
    set_private(src, { [PRIVATE_KEY] = true })
end

local function is_ours(src)
    return get_private(src, PRIVATE_KEY, obs.obs_data_get_bool)
end

-- Is the source, which is in the scene, the item the script created for it? The
-- private mark counts or, failing that, the name "<scene> · item ...".
local function is_scene_item(src, scene_name_)
    if not kind_of(src) then return false end
    local base = scene_name_ .. ITEM_SUFFIX
    local name = obs.obs_source_get_name(src)
    return is_ours(src) or name == base or name:sub(1, #base + 1) == base .. " "
end

-- Item created by the script in the scene (with a reference; the caller releases it)
-- or nil
local function scene_item_source(scene_name_)
    local scene_src = find_source(scene_name_)
    if not scene_src then return nil end
    local scene = obs.obs_scene_from_source(scene_src)
    local found
    if scene then
        for_each_item_with_groups(scene, function(_, src)
            if not found and is_scene_item(src, scene_name_) then
                found = obs.obs_source_get_ref(src)
            end
        end)
    end
    obs.obs_source_release(scene_src)
    return found
end

-- What the script noted when creating the scene, or nil if it has no item of ours:
--   uuid                    of the scene ("" if created by a version without these notes)
--   base_uuid, base_given,  the base scene and its two names (see given_name)
--   base_shown
--   number, name            the ones given to the scene
--   copy = true             the user duplicated the created scene: the copy shares the
--                           item, but has another uuid
local function created_data(scene_name_)
    local scene_src = find_source(scene_name_)
    if not scene_src then return nil end
    local scene = obs.obs_scene_from_source(scene_src)
    local uuid, data = obs.obs_source_get_uuid(scene_src), nil
    if scene then
        for_each_item_with_groups(scene, function(_, src)
            if (data and data.uuid == uuid) or not is_scene_item(src, scene_name_) then return end
            local d = {}
            for field, key in pairs(DATA) do d[field] = get_private(src, key) end
            d.number = get_private(src, DATA.number, obs.obs_data_get_int)
            d.copy = d.uuid ~= "" and d.uuid ~= uuid
            if not data or d.uuid == uuid then data = d end
        end)
    end
    obs.obs_source_release(scene_src)
    return data
end

-- Source with this uuid (with a reference; the caller releases it) or nil
local function source_by_uuid(uuid)
    local src = obs.obs_get_source_by_uuid(uuid)
    if src and obs.obs_source_removed(src) then   -- on its way out
        obs.obs_source_release(src)
        return nil
    end
    return src
end

-- Does the created scene belong to the sequence? While the base scene it came from exists,
-- only that one owns it; afterwards, the one in the list with its name.
local function belongs_to(data, seq, base)
    if data.base_uuid == base.uuid then return true end
    if data.base_shown ~= seq.base_scene and data.base_given ~= base.given then return false end
    local owner = source_by_uuid(data.base_uuid)
    if owner then obs.obs_source_release(owner) end
    return owner == nil
end

-- { n, name, ours, data } if the scene is one of the 02, 03, ... of the sequence, or nil.
-- A created scene is known by its notes, whatever its name is now. Without notes, the name
-- decides, and `ours` tells if the script created it.
-- `name` comes without a mark; current_name (optional) is the one in OBS.
local function sequence_entry(seq, base, name, current_name)
    local data = created_data(current_name or name)
    if data and data.uuid ~= "" then
        if data.copy or not belongs_to(data, seq, base) then return nil end
        return { n = data.number, name = name, ours = true, data = data }
    end
    local n = scene_number(name, base.prefix)
    return n and { n = n, name = name, ours = data ~= nil, data = data }
end

-- The existing scenes 02, 03, ... of the sequence (see sequence_entry). There may be
-- more than one with the same n ("Slide 08" and "Slide 08 🚨🚨🚨").
local function sequence_scenes(seq, base)
    local r = {}
    base = base or base_of(seq)
    for _, name in ipairs(scene_names()) do
        local entry = sequence_entry(seq, base, unmarked(name), name)
        if entry then r[#r + 1] = entry end
    end
    return r
end

-- { [name] = true } of all sources used in some scene, including inside OBS groups.
-- The scene `except` (optional) does not count.
local function sources_in_use(except)
    local used = {}
    for_each_scene(function(scene, scene_name_)
        if unmarked(scene_name_) == except then return end
        for_each_item_with_groups(scene, function(_, _, name) used[name] = true end)
    end)
    return used
end

-- Is the item also in some scene other than `scene_name_`? (e.g. the user copied a
-- slide's item to another scene: it cannot vanish from there)
local function used_elsewhere(item_src, scene_name_)
    return sources_in_use(scene_name_)[obs.obs_source_get_name(item_src)] == true
end

-- The created scenes of the sequence, to delete: returns their names (a list), the same as
-- { [name] = true } and the reason why they cannot be deleted, or nil.
-- `generating`: to create them again. Then a scene made by hand with the same prefix (e.g.
-- "Talk 2025") blocks the whole sequence; when only deleting, it just stays.
local function check_removal(seq, base, generating)
    local names, going, foreign, live = {}, {}, {}, false
    local on_air = program_scene_name()
    for _, c in ipairs(sequence_scenes(seq, base)) do
        if c.ours then
            names[#names + 1] = c.name
            going[c.name] = true
        elseif generating then
            foreign[#foreign + 1] = c.name
        end
        if c.name == on_air and (c.ours or generating) then live = true end
    end
    -- A created scene may be inside another one, even on air: it would vanish from there
    local used, where = find_use(going, going)
    local refusal
    if live then
        refusal = (generating and MSG.on_air or MSG.on_air_delete):format(on_air)
    elseif #foreign > 0 then
        table.sort(foreign)
        refusal = MSG.foreign_scenes:format(table.concat(foreign, ", "))
    elseif used then
        refusal = MSG.scene_inside:format(used, where)
    end
    return names, going, refusal
end

local function remove_scenes(names)
    for _, name in ipairs(names) do
        local item_src = scene_item_source(name)   -- found before deleting the scene
        local keep = item_src ~= nil and used_elsewhere(item_src, name)
        local scene = obs.obs_get_source_by_name(name)
        if scene then
            obs.obs_source_remove(scene)
            obs.obs_source_release(scene)
        end
        if item_src then
            if not keep then obs.obs_source_remove(item_src) end
            obs.obs_source_release(item_src)
        end
    end
end

-- --------------------------------------------------------------------------
-- Orphan items (in no scene): deleting a scene does not delete its sources
-- --------------------------------------------------------------------------

-- Item created by the script: it has the invisible mark or the name
-- "<scene of a sequence> · item ..."
local function is_sequence_item(src)
    if is_ours(src) then return true end
    local scene = obs.obs_source_get_name(src):match("^(.-)" .. escape_pattern(ITEM_SUFFIX))
    if not scene then return false end
    for _, seq in ipairs(cfg.sequences) do
        if scene_number(scene, base_of(seq).prefix) then return true end
    end
    return false
end

-- Deletes the items created by the script that are in no scene.
-- Returns how many were deleted.
local function delete_orphan_items()
    local used = sources_in_use()
    local deleted = 0
    local sources = obs.obs_enum_sources()
    if sources then
        for _, src in ipairs(sources) do
            if kind_of(src)
               and not obs.obs_source_removed(src)   -- e.g. still held by a transition
               and not used[obs.obs_source_get_name(src)]
               and is_sequence_item(src) then
                obs.obs_source_remove(src)
                deleted = deleted + 1
            end
        end
        obs.source_list_release(sources)
    end
    return deleted
end

-- Scene deleted by hand: deletes along the item the script created for it
local function on_remove(cd)
    if paused then return end
    local src = obs.calldata_source(cd, "source")
    local scene = src and obs.obs_scene_from_source(src)
    if not scene then return end   -- not a scene

    local name = unmarked(obs.obs_source_get_name(src))
    local items = {}
    for_each_item_with_groups(scene, function(_, item_src)
        if is_scene_item(item_src, name) then
            items[#items + 1] = obs.obs_source_get_ref(item_src)
        end
    end)

    for _, item_src in ipairs(items) do
        if not used_elsewhere(item_src, name) then obs.obs_source_remove(item_src) end
        obs.obs_source_release(item_src)
    end
end

local function select_in_preview(name, fallback)
    local src = obs.obs_get_source_by_name(name)
    obs.obs_frontend_set_current_preview_scene(src or fallback)
    if src then obs.obs_source_release(src) end
end

local function read_item_props(item)
    local v = {}
    for i, pair in ipairs(ITEM_PROPS) do
        if obs[pair[1]] and obs[pair[2]] then v[i] = obs[pair[1]](item) end
    end
    return v
end

local function apply_item_props(item, v)
    for i, pair in ipairs(ITEM_PROPS) do
        if v[i] ~= nil then obs[pair[2]](item, v[i]) end
    end
end

-- Makes sure the other items of the new scene (camera, logo...) have the same
-- lock/properties as in the base scene. Right after the copy the items are in the
-- same order; the copied group has another name ("Slides 2"), so the comparison is
-- by position, checking the name of the sources that are not groups.
local function sync_items(base_scene, new_scene)
    local props = {}
    for_each_item_with_groups(base_scene, function(item, _, name)
        props[#props + 1] = { name = name, group = obs.obs_sceneitem_is_group(item),
                              v = read_item_props(item) }
    end)
    local i = 0
    for_each_item_with_groups(new_scene, function(item, _, name)
        i = i + 1
        local p = props[i]
        if p and (p.name == name or p.group and obs.obs_sceneitem_is_group(item)) then
            apply_item_props(item, p.v)
        end
    end)
end

-- Removes from the copy the other items of the sequence (the base scene is not
-- changed). Returns true if any of them was visible.
local function remove_sequence(scene, text)
    local any_visible = false
    for_each_item_with_groups(scene, function(item, src, name)
        if kind_of(src) and (in_sequence(name, text)
                             or get_private(src, SOURCES_KEY) ~= "") then
            if obs.obs_sceneitem_visible(item) then any_visible = true end
            obs.obs_sceneitem_remove(item)
        end
    end)
    return any_visible
end

-- `data`: what to note about the scene (see created_data)
local function create_scene(base_scene, ref, name, file, file_num, data)
    local new_scene = obs.obs_scene_duplicate(base_scene, name, obs.OBS_SCENE_DUP_REFS)
    local item_src
    local ok, err = pcall(function()
        sync_items(base_scene, new_scene)

        local other_visible = remove_sequence(new_scene, ref.text)
        local old
        for_each_item_with_groups(new_scene, function(item, _, item_name_)
            if unmarked(item_name_) == ref.name then old = item end
        end)
        if not old then fail(MSG.reference_gone:format(ref.name)) end
        local container = obs.obs_sceneitem_get_scene(old)   -- the scene or the copied group
        local position = item_index(container, old)

        local info = obs.obs_transform_info()
        get_info(old, info)
        local crop = obs.obs_sceneitem_crop()
        obs.obs_sceneitem_get_crop(old, crop)
        -- With another item of the sequence visible, the reference is hidden only for that
        local visible = obs.obs_sceneitem_visible(old) or other_visible
        local props = read_item_props(old)

        item_src = copy_source(obs.obs_sceneitem_get_source(old), item_name(name, file_num),
                               file)
        if not item_src then fail(MSG.not_created:format(item_name(name, file_num))) end
        mark_as_ours(item_src)
        local notes = { [DATA.uuid] = obs.obs_source_get_uuid(obs.obs_scene_get_source(new_scene)) }
        for field, value in pairs(data) do notes[DATA[field]] = value end
        set_private(item_src, notes)

        -- The old one leaves only afterwards: in a group, removing it first would make
        -- OBS recompute the group size and shift the new item
        local item = obs.obs_scene_add(container, item_src)
        set_info(item, info)
        obs.obs_sceneitem_set_crop(item, crop)
        obs.obs_sceneitem_set_visible(item, visible)
        obs.obs_sceneitem_set_order_position(item, position)   -- right below the old one
        obs.obs_sceneitem_remove(old)
        apply_item_props(item, props)   -- lock last (lock after positioning)
    end)
    if not ok then
        -- Does not leave a half-made scene in the list
        obs.obs_source_remove(obs.obs_scene_get_source(new_scene))
        if item_src then obs.obs_source_remove(item_src) end
    end
    if item_src then obs.obs_source_release(item_src) end
    obs.obs_scene_release(new_scene)
    if not ok then abort(err) end
end

-- --------------------------------------------------------------------------
-- Processing a sequence
-- --------------------------------------------------------------------------

-- Checks everything before touching any scene; if something prevents it, calls fail().
-- Returns { ref, list, old, names }: list = see list_files; old = scenes to delete;
-- names[n] = name of scene n to create; names[1] = name of the base scene, which shows
-- the description of its file, if any.
local function check_sequence(seq, base_scene)
    local ref = find_reference(base_scene)
    if ref.problem then fail(ref.problem) end
    seq.width = ref.width
    local list, base = list_files(ref.file, ref.kind), base_of(seq)

    local old, going, refusal = check_removal(seq, base, true)
    if refusal then fail(refusal) end

    local names = { with_description(base.given, list.descriptions[1]) }
    for n = 2, #list.files do
        names[n] = scene_name(seq, base.prefix, n, list.problems[n] ~= nil, list.descriptions[n])
    end
    going[seq.base_scene] = true   -- its own name
    check_new_names(names, going)

    return { ref = ref, list = list, old = old, names = names }
end

-- Changes the name of the base scene, here and in the list (see given_name)
local function show_base_name(seq, base_src, name)
    local old = show_name(base_src, name)
    if name == old then return end
    rename_in_list(config, old, name)
    trail.rename(old, name)
    seq.base_scene = name
end

-- Gives the base scene, if it exists, the name the user chose
local function restore_base_name(seq)
    local src = find_source(seq.base_scene)
    if not src then return end
    if obs.obs_scene_from_source(src) then show_base_name(seq, src, given_name(src)) end
    obs.obs_source_release(src)
end

-- Deletes the old scenes and creates 02..N in increasing order (files has no gaps:
-- items in doubt come with ""). Each one goes right below the previous one, selected
-- in the preview.
local function recreate_scenes(seq, base_src, base_scene, plan)
    remove_scenes(plan.old)
    trail.forget(seq.base_scene)   -- the items may have changed
    show_base_name(seq, base_src, plan.names[1])
    local data = { base_uuid = obs.obs_source_get_uuid(base_src),
                   base_given = given_name(base_src), base_shown = seq.base_scene }

    local list, total = plan.list, #plan.list.files
    local previous = seq.base_scene
    for n = 2, total do
        local name = plan.names[n]
        select_in_preview(previous, base_src)
        data.number, data.name = n, name
        create_scene(base_scene, plan.ref, name, list.files[n], n + list.base - 1, data)
        if list.problems[n] then
            log(obs.LOG_WARNING, seq.base_scene, MSG.no_file:format(name, list.problems[n]))
        end
        previous = name
    end
    log_result(seq.base_scene, MSG.summary:format(total, #plan.old, total - 1), list,
               plan.ref.tip)
end

local function process_sequence(seq)
    local base_src = find_source(seq.base_scene)
    local base_scene = base_src and obs.obs_scene_from_source(base_src)
    local ok, err = pcall(function()
        if not base_scene then fail(MSG.base_missing) end   -- or it is a source
        recreate_scenes(seq, base_src, base_scene, check_sequence(seq, base_scene))
    end)
    if base_src then obs.obs_source_release(base_src) end
    if not ok then report(seq.base_scene, err) end
end

-- --------------------------------------------------------------------------
-- Trail: marks on the last scenes shown
-- --------------------------------------------------------------------------

local marked = {}         -- { [name] = mark } of the scenes marked now

-- Base scene of the sequence the scene belongs to, or nil. `name` comes without a
-- mark; current_name (optional) is the one in OBS.
local function sequence_of_scene(name, current_name)
    for _, seq in ipairs(cfg.sequences) do
        if name == seq.base_scene then return name end
        local entry = sequence_entry(seq, base_of(seq), name, current_name)
        if entry and entry.ours then return seq.base_scene end
    end
    return nil
end

local function set_mark(name, mark, current_name)
    local src = find_source(current_name or name)
    if not src then return end
    renaming = true
    if obs.obs_source_get_name(src) ~= name .. mark then
        obs.obs_source_set_name(src, name .. mark)
    end
    renaming = false
    obs.obs_source_release(src)
end

-- Leaves the scenes with the marks of { [name] = mark }, and the others without a
-- mark. May only be called on the UI thread.
local function apply_marks(marks)
    for name in pairs(marked) do
        if not marks[name] then set_mark(name, "") end
    end
    for name, mark in pairs(marks) do set_mark(name, mark) end
    marked = marks
end

local function check_trails()
    if paused then return end
    local current = cfg.trail and unmarked(program_scene_name())   -- false = trail off
    if not trail.changed(current) then return end

    local marks = {}
    if current then
        marks = trail.show({ current }, { [current] = sequence_of_scene(current) })
        for name in pairs(marks) do
            if not sequence_of_scene(name) then marks[name] = nil end   -- left the list
        end
    end
    trail.request(current, (next(marks) or next(marked)) and marks or nil)
end

-- Removes from `marks` the base scenes without any generated scene: with no
-- sequence, the mark says nothing (e.g. the scene is used only with the sources
-- script). May only be called on the UI thread.
local function skip_lonely_bases(marks)
    for _, seq in ipairs(cfg.sequences) do
        local has_generated = false
        for _, c in ipairs(marks[seq.base_scene] and sequence_scenes(seq) or {}) do
            if c.ours then has_generated = true break end
        end
        if not has_generated then marks[seq.base_scene] = nil end
    end
end

-- Removes the marks of all scenes of the sequences, including the ones saved in the
-- collection (only on the UI thread); the next check puts back the ones that apply
local function clear_marks()
    trail.cancel()
    apply_marks({})
    for _, name in ipairs(scene_names()) do
        local clean = unmarked(name)
        if clean ~= name and sequence_of_scene(clean, name) then set_mark(clean, "", name) end
    end
end

-- --------------------------------------------------------------------------
-- Buttons
-- --------------------------------------------------------------------------

-- Two sequences with the same prefix ("Slide" and "Slide 1") would generate the same
-- names. Returns the sequences without conflict and the conflicts ("Slide / Slide 1").
local function split_conflicts()
    local by_prefix, prefixes = {}, {}   -- [prefix] = names of the base scenes
    for _, seq in ipairs(cfg.sequences) do
        local prefix = base_of(seq).prefix
        prefixes[seq] = prefix
        by_prefix[prefix] = by_prefix[prefix] or {}
        table.insert(by_prefix[prefix], seq.base_scene)
    end
    local free, conflicts = {}, {}
    for _, seq in ipairs(cfg.sequences) do
        local bases = by_prefix[prefixes[seq]]
        if #bases == 1 then
            free[#free + 1] = seq
        elseif bases[1] == seq.base_scene then   -- describes each conflict once
            conflicts[#conflicts + 1] = table.concat(bases, " / ")
        end
    end
    return free, conflicts
end

-- The scene in the preview and its sequence (or, if it is in none, the first one acted
-- on), for restore_preview
local function note_preview(seqs)
    local noted = { name = "", seq = seqs[1] }
    local prev = obs.obs_frontend_get_current_preview_scene()
    if not prev then return noted end
    noted.name, noted.uuid = obs.obs_source_get_name(prev), obs.obs_source_get_uuid(prev)
    obs.obs_source_release(prev)
    local base = sequence_of_scene(noted.name)
    for _, seq in ipairs(cfg.sequences) do
        if seq.base_scene == base then noted.seq = seq end
    end
    return noted
end

-- Puts the preview back on the noted scene (the base scene may have another name now), on
-- the new one with its name or, if there is none, on the base scene
local function restore_preview(noted)
    local target = noted.uuid and source_by_uuid(noted.uuid)
             or obs.obs_get_source_by_name(noted.name)
             or obs.obs_get_source_by_name(noted.seq.base_scene)
    if target then
        obs.obs_frontend_set_current_preview_scene(target)
        obs.obs_source_release(target)
    end
end

-- Generates the sequences of `seqs` (default: all listed)
local function generate(seqs)
    if #cfg.sequences == 0 then
        log(obs.LOG_ERROR, nil, MSG.no_sequences)
        return
    end
    if not obs.obs_frontend_preview_program_mode_active() then
        log(obs.LOG_ERROR, nil, MSG.need_studio)
        return
    end
    seqs = seqs or cfg.sequences
    local free, conflicts = split_conflicts()
    local is_free, todo = {}, {}
    for _, seq in ipairs(free) do is_free[seq] = true end
    for _, seq in ipairs(seqs) do
        if is_free[seq] then todo[#todo + 1] = seq end
    end
    if #todo < #seqs then
        log(obs.LOG_ERROR, nil, MSG.same_prefix:format(table.concat(conflicts, "; ")))
    end

    clear_marks()   -- from here on names are compared without the mark
    -- A scene 02+ in the preview will be deleted and recreated
    local preview = note_preview(seqs)
    for _, seq in ipairs(todo) do process_sequence(seq) end
    local orphans = delete_orphan_items()
    if orphans > 0 then log(obs.LOG_INFO, nil, MSG.orphans:format(orphans)) end
    restore_preview(preview)
end

-- Deletes the scenes 02+ created by the script in the sequences of `seqs` (default:
-- all listed), without recreating them. `quiet`: says nothing about a sequence with
-- nothing to delete.
local function delete_created(seqs, quiet)
    if #cfg.sequences == 0 then
        log(obs.LOG_ERROR, nil, MSG.no_sequences)
        return
    end
    seqs = seqs or cfg.sequences
    clear_marks()
    local preview = note_preview(seqs)
    for _, seq in ipairs(seqs) do
        local names, _, refusal = check_removal(seq, base_of(seq), false)
        if refusal then
            log(obs.LOG_ERROR, seq.base_scene, refusal)
        else
            remove_scenes(names)
            trail.forget(seq.base_scene)
            restore_base_name(seq)
            if #names > 0 or not quiet then
                log(obs.LOG_INFO, seq.base_scene, MSG.deleted:format(#names))
            end
        end
    end
    delete_orphan_items()
    restore_preview(preview)
end

-- --------------------------------------------------------------------------
-- Hotkeys
-- --------------------------------------------------------------------------

-- Runs the action of a hotkey on the sequence of the preview scene (a base scene or
-- one generated from it; outside Studio Mode, the selected scene) or, with `all`, on all
-- of them. The other sequence script may share the delete key: whoever
-- has nothing to delete stays silent, so that only the one that acted (or refused) speaks.
local function run_action(action, all)
    if action == "generate" and not obs.obs_frontend_preview_program_mode_active() then
        generate()   -- only says that Studio Mode is needed
        return
    end
    local seqs = cfg.sequences
    if not all then
        local name = unmarked(take_name(target_scene()))
        local base = sequence_of_scene(name)
        seqs = {}
        for _, seq in ipairs(cfg.sequences) do
            if seq.base_scene == base then seqs = { seq } end
        end
        if #seqs == 0 then
            if action ~= "delete" then
                log(obs.LOG_INFO, name ~= "" and name or nil, MSG.not_focused)
            end
            return
        end
    end
    if action == "generate" then generate(seqs) else delete_created(seqs, true) end
end

local HOTKEYS = {   -- the names never change
    { key = "generate_hotkey", name = "sequence_to_scenes.generate",
      action = requests("generate"), text = "generate_hotkey" },
    { key = "generate_all_hotkey", name = "sequence_to_scenes.generate_all",
      action = requests("generate", true), text = "generate_all_hotkey" },
    { key = "delete_hotkey", name = "sequence_to_scenes.delete",
      action = requests("delete"), text = "delete_hotkey" },
    { key = "delete_all_hotkey", name = "sequence_to_scenes.delete_all",
      action = requests("delete", true), text = "delete_all_hotkey" },
    { key = "clear_trail_hotkey", name = "sequence_to_scenes.clear_trail",
      action = trail.clear, text = "clear_hotkey" },
}

-- --------------------------------------------------------------------------
-- OBS events
-- --------------------------------------------------------------------------

local function on_event(event)
    if is_leaving_collection(event) then
        paused = true    -- OBS is about to remove all scenes
        trail.clear()
        trail.cancel()
        marked, pending_action = {}, nil
    elseif is_collection_ready(event) then
        paused = false
        trail.clear()
        clear_marks()   -- the ones saved in the collection
    end
end

-- --------------------------------------------------------------------------
-- Reading and writing the configuration
-- --------------------------------------------------------------------------

local function read_sequences(settings)
    local seqs = {}
    for _, line in ipairs(read_lines(settings)) do
        seqs[#seqs + 1] = { base_scene = line }
    end
    return seqs
end

local function apply_config(settings)
    apply_common_config(settings, HOTKEYS)
    cfg.sequences = read_sequences(settings)
    cfg.dot = obs.obs_data_get_bool(settings, DOT_KEY)
end

-- --------------------------------------------------------------------------
-- Renaming scenes and sources in OBS
-- --------------------------------------------------------------------------

-- Renames a created scene and its item: "<scene> · item 5" -> "<target> · item 5".
-- Returns false if the name is taken.
local function rename_created(name, target, item_src)
    local existing = obs.obs_get_source_by_name(target)
    if existing then
        obs.obs_source_release(existing)
        return false
    end
    local scene = obs.obs_get_source_by_name(name)
    if scene then
        obs.obs_source_set_name(scene, target)
        trail.rename(name, target)
        obs.obs_source_release(scene)
    end
    local suffix = obs.obs_source_get_name(item_src):sub(#name + 1)
    obs.obs_source_set_name(item_src, target .. suffix)
    return true
end

-- The prefix of the sequence changed: { [name] = new name } of the created scenes that
-- follow it, which are the ones with the old prefix in their names, except those the user
-- renamed. `entries`: see sequence_entry.
local function names_with_prefix(entries, old_prefix, new_prefix)
    local numbered = "^" .. escape_pattern(old_prefix) .. "(%d.*)$"
    local unnumbered = "^" .. escape_pattern(unnumbered_prefix(old_prefix)) .. "(.+)$"
    local function renamed_along(name)
        local dot = name:sub(1, #DOT) == DOT and DOT or ""
        name = name:sub(#dot + 1)
        local rest = name:match(numbered)
        if rest then return dot .. new_prefix .. rest end
        rest = name:match(unnumbered)
        return rest and dot .. unnumbered_prefix(new_prefix) .. rest
    end
    local names = {}
    for _, c in ipairs(entries) do
        local by_user = c.ours and c.data.uuid ~= "" and c.data.name ~= c.name
        local target = c.ours and not by_user and renamed_along(c.name)
        if target and target ~= c.name then names[c.name] = target end
    end
    return names
end

-- The base scene, called `old_given` by the user, was renamed: scenes 02, 03, ... (and
-- their items) follow it (see names_with_prefix).
local function rename_derived(old_given, new)
    local seq, old_prefix = { base_scene = new }, prefix_of(old_given)
    local base = base_of(seq)
    -- The scenes without notes are found by the old prefix
    local entries = sequence_scenes(seq, { given = base.given, uuid = base.uuid,
                                           prefix = old_prefix })
    local names = names_with_prefix(entries, old_prefix, base.prefix)
    for _, c in ipairs(entries) do
        local item_src = c.ours and scene_item_source(c.name)   -- a scene made by hand stays
        if item_src then
            local target = names[c.name]
            local done = target and rename_created(c.name, target, item_src)
            if target and not done then
                log(obs.LOG_WARNING, new, MSG.not_renamed:format(c.name, target))
            end
            if c.data.uuid ~= "" then
                set_private(item_src, { [DATA.base_given] = base.given, [DATA.base_shown] = new,
                                        [DATA.name] = done and target or c.data.name })
            end
            obs.obs_source_release(item_src)
        end
    end
end

-- Keeps the list up to date when a base scene is renamed
local function on_rename(cd)
    if renaming or not config then return end
    local old, new = rename_names(cd)
    if not old or not new or old == new then return end   -- only the mark changed
    if marked[old] then   -- the next check fixes the mark of the new name
        marked[new], marked[old] = marked[old], nil
        trail.recheck()
    end

    local ok, err = pcall(function()
        trail.rename(old, new)   -- a created scene stays in its sequence
        if not rename_in_list(config, old, new) then return end
        clear_marks()   -- the sequence's scenes are found by the name without the mark
        local src = find_source(new)
        local old_given = src and given_name(src, old) or old
        renaming = true
        rename_derived(old_given, new)
        if src then
            show_name(src, new)   -- notes the new given name
            obs.obs_source_release(src)
        end
        apply_config(config)
        log(obs.LOG_INFO, nil, MSG.renamed:format(old, new))
    end)
    renaming = false
    if not ok then log(obs.LOG_ERROR, nil, MSG.rename_error:format(tostring(err))) end
end

-- --------------------------------------------------------------------------
-- Interface and script life cycle
-- --------------------------------------------------------------------------

-- Warning about the marks: draws attention until the user checks "Got it"; then it
-- becomes discreet and the checkbox goes away (the OBS Defaults button brings both back)
local UNDERSTOOD_KEY = "trail_warning_understood"

local function adjust_trail_warning(props, settings)
    local understood = obs.obs_data_get_bool(settings, UNDERSTOOD_KEY)
    local warning = obs.obs_properties_get(props, "trail_warning")
    obs.obs_property_set_description(warning, understood
        and "<small><font color='gray'>" .. MSG.trail_warning .. "</font></small>"
        or "⚠️ " .. MSG.trail_warning)
    obs.obs_property_text_set_info_type(warning,
        understood and obs.OBS_TEXT_INFO_NORMAL or obs.OBS_TEXT_INFO_WARNING)
    for _, name in ipairs({ UNDERSTOOD_KEY, "understood_spacer" }) do
        obs.obs_property_set_visible(obs.obs_properties_get(props, name), not understood)
    end
end

function script_defaults(settings)
    set_common_defaults(settings)
    obs.obs_data_set_default_bool(settings, DOT_KEY, true)
end

function script_properties()
    local props = obs.obs_properties_create()
    add_language_option(props)   -- first: whoever does not read the language finds it
    obs.obs_properties_add_text(props, "usage_info", label("usage_info", "usage"),
                                obs.OBS_TEXT_INFO)
    add_list(props, config)
    add_format_option(props, function(format)
        obs.obs_property_list_add_string(format, MSG.format_scene, FORMAT_SCENE)
    end)
    add_trail_option(props)
    local warning = obs.obs_properties_add_text(props, "trail_warning", MSG.trail_warning,
        obs.OBS_TEXT_INFO)
    obs.obs_property_text_set_info_word_wrap(warning, false)
    redraw_with("trail_warning", function(_, ps, s) adjust_trail_warning(ps, s) end)
    local box = obs.obs_properties_add_bool(props, UNDERSTOOD_KEY,
                                            label(UNDERSTOOD_KEY, "understood"))
    obs.obs_property_set_modified_callback(box, function(ps, _, new_settings)
        adjust_trail_warning(ps, new_settings)
        return true
    end)
    obs.obs_properties_add_text(props, "understood_spacer", " ", obs.OBS_TEXT_INFO)
    adjust_trail_warning(props, config)
    obs.obs_properties_add_bool(props, DOT_KEY, label(DOT_KEY, "dot_option"))
    obs.obs_properties_add_button(props, "generate", label("generate", "generate_button"),
        function(ps) generate() update_warning(ps, config) return true end)
    obs.obs_properties_add_button(props, "clear_trail", label("clear_trail", "clear_button"),
        function() trail.clear() return false end)
    obs.obs_properties_add_button(props, "delete", label("delete", "delete_button"),
        function(ps) delete_created() update_warning(ps, config) return true end)
    return props
end

function script_load(settings)
    config = settings
    apply_config(settings)
    register_hotkeys(settings, HOTKEYS)
    obs.obs_frontend_add_event_callback(on_event)
    obs.timer_add(check_trails, INTERVAL_MS)
    local sh = obs.obs_get_signal_handler()
    obs.signal_handler_connect(sh, "source_rename", on_rename)
    obs.signal_handler_connect(sh, "source_remove", on_remove)
end

function script_unload()
    local sh = obs.obs_get_signal_handler()
    obs.signal_handler_disconnect(sh, "source_rename", on_rename)
    obs.signal_handler_disconnect(sh, "source_remove", on_remove)
    if not paused then clear_marks() end   -- script removed or reloaded
end

-- Called by OBS on the UI thread, when saving the collection
function script_save(settings)
    save_hotkeys(settings, HOTKEYS)
    local action, all = take_action()
    if action and not paused then run_action(action, all) end
    local marks = not paused and trail.take()
    if marks then
        skip_lonely_bases(marks)
        apply_marks(marks)
    end
end

function script_update(settings)
    apply_config(settings)
end
