--[[
sequence-to-sources.lua  -  Script for OBS Studio 30+ (Tools > Scripts)
Lua is built into OBS: nothing to install (Windows, Linux, macOS).

Variant of sequence-to-scenes.lua: instead of creating one SCENE per file, it
creates one SOURCE per file, all inside the original scene, right below the
reference source. The items may be images (Image source) or videos (Media
source): all of the reference's type. Both scripts can be loaded at the same time.

The source of the first item (the REFERENCE) is recognized by its name, in the
pattern

    1 - <text> (REF)        e.g. "1 - news (REF)", "01 - talk (REF)"

The text is free and tells one sequence from the others: source names are unique
in the whole of OBS. It may be left out ("1 - (REF)") when the files have the number at
the start (see Names). Each scene has a single reference: with more than one, the
script warns and does not generate, navigate or mark anything in it (Delete still
works). For another sequence, use another scene.

The reference may sit loose in the scene or inside an OBS group. The created
sources go to the same place: with 30 items in a group, the source list shows a
single row, and the whole group can be moved or resized at once. If the reference
changes place, the next Generate recreates the sources next to it.

Example: the scene "Event" has the source "01 - slides (REF)", showing 5.jpg, and
the folder has 1.jpg to 14.jpg. After Generate, the source list becomes:

    (whatever was above)
    01 - slides (REF)    <- reference (5.jpg), never deleted
    02 - slides          <- created by the script (6.jpg, 7.jpg, ...)
    03 - slides
    ...
    10 - slides          <- 14.jpg
    (whatever was below)

For the reference of each listed scene:
  1. The folder and the file name pattern come from the reference's file
     (Slide1.JPG -> Slide2.JPG, ...). Its number is the starting point: with
     foobar-2.jpg in the reference, foobar-1.jpg is ignored. The number may also
     be at the start (1 - Opening.mp4, 2 - Interview.mov; see Names). If the reference's
     file is not in the folder, or more than 50 numbers are missing (a stray
     20251221.jpg among 1.jpg, 2.jpg...), nothing is changed.
  2. Each run deletes the sources the script created before and recreates them,
     one per file. Only sources carrying the script's invisible mark are touched.
     If a name to create is taken, or a created source is also in another scene,
     nothing is changed. Hotkeys set on the created sources are lost on every run.
  3. The new sources copy from the reference: position, size, crop, filters and
     lock. They are always born HIDDEN (eye off), so that only item 1 shows. If the
     visible item was one of the deleted ones (see Navigation), the reference
     becomes visible again; otherwise its visibility does not change.
  4. Names: "<no. in the sequence> - <text>". The number is the position, not the
     file's. If the reference starts with "01", the others also get a leading zero
     ("02", "03"...); with "1", they do not ("2", "3"...).
     With the number at the start of the files, the rest of the file name goes into
     the source's, in the format chosen on the screen ("02 - Interview - slides"),
     and the reference shows its own ("01 - Opening - slides (REF)") until the
     created sources are deleted.
     The same reference cannot be used in two listed scenes, since the names would
     repeat: use a reference with another text in each scene.
  5. When in doubt (repeated number, like 8.jpg and 08.jpg, or a number missing in
     the middle) the source is created WITHOUT a file, with "🚨🚨🚨" after the
     number and a warning in the log. Once the folder is fixed, the next Generate
     solves it.
  6. Renaming a listed scene or a reference in OBS is followed by the script. A new
     text in the reference goes to the names of the created sources, except the ones
     you renamed.

Navigation: the "previous item" and "next item" buttons and hotkeys show one item
of the sequence at a time and hide the others. The same pair of hotkeys works for
all scenes: it acts on the scene in the PREVIEW (or, outside Studio Mode, on the
selected scene). It only touches the reference and the sources created from it;
camera, logo etc. stay as they are. It stops at the last and at the first item: it
does not wrap around. The order is that of the files, not that of the list: an
item moved out of place in the list is still shown in its turn.
The keys are set in Settings > Hotkeys.
It only works for the listed scenes: once a scene leaves the list, the script no
longer touches it. Turning on an item's eye by hand also hides the others of the
same sequence.

Hotkeys "generate sources" and "delete created sources": no key is set by default.
There are two of each: one acts on the scene in the preview (or, outside Studio Mode,
the selected one), the other on all listed scenes, like the buttons. The same
protections apply.

Trail (on by default; turned off on the script screen): the last three items shown
get a mark at the end of their names. The eye still shows the preview's item.
    11 - slides  •      third to last
    12 - slides  ●      second to last
    13 - slides  🔴     in Program now (⭕ = was the last one, but is not on air)
Only the sequence shown last has a trail: showing an item of another sequence
removes the marks of the previous one. The "Clear trail" button and hotkey remove
the marks, as does turning off the eye of the only visible item; if an item is on
air, it stays marked. The trail also restarts when the sources are recreated and
when OBS is reopened. The script ignores the marks when comparing names.

Highlight (on by default; turned off on the script screen): the item with its eye
on gets a 👈 at the end of its name ("18 - slides   👈"), after the trail mark.
With the trail on and no mark on that item, a ⚫ holds the place
("18 - slides  ⚫   👈"), to align the 👈.

The "Delete created sources" button removes the sources created by the script
(from 2 on) in the listed scenes, without recreating them. The reference stays
and, if the visible item was one of the deleted ones, shows again.

If a source from 2 on is on air, Generate and Delete do not change the scene. With
the reference (item 1) on air, they work. Outside Studio Mode the selected scene is
always in Program, so this only applies while streaming, recording or using the
virtual camera.

Requirements: OBS 30+. Studio Mode is not required.

Credits: the previous/next navigation was inspired by
source-toggler-and-chooser.lua, published on the OBS website, which in turn is
based on Exeldro's "source toggler". That script shows one source at a time among
all of a scene's or of an OBS group's; the idea of using groups also came from it.
This one goes only through the reference and the sources created from it, loose
in the scene or in a group.
]]

local obs = obslua
local VERSION = "dev"   -- set by the release build from the tag (v1.2.0 -> "1.2.0")

-- Private setting of the created sources with the item number: the name may not have it
local NUMBER_KEY = "sequence_to_sources_number"
-- And with the name the script gave them, to know the ones the user renamed
local NAME_KEY = "sequence_to_sources_name"

local cfg = { scenes = {}, trail = false, highlight = false, name_format = "full" }
local LIST_KEY = "scenes"           -- scene list in the settings
local HIGHLIGHT_KEY = "highlight"   -- option to highlight the visible item
local config = nil                  -- script settings (kept in script_load)
local renaming = false              -- avoids reacting to renames made by the script itself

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
    not_renamed = "Did not rename '%s': '%s' already exists.",
    loose_in_scene = "loose in the scene",
    in_group = "in the group '%s'",
    many_refs = "More than one reference in the scene; leave only one",
    not_added = "OBS did not add the source '%s' to the scene.",
    item_on_air = "'%s' is on air. Put item 1 or another scene in Program and try again.",
    used_elsewhere = "The source '%s', created by this script, is also in the scene '%s' and "
        .. "would vanish from there. Remove it from that scene. Nothing was changed in this "
        .. "sequence.",
    used_elsewhere_delete = "The source '%s', created by this script, is also in the scene '%s' "
        .. "and would vanish from there. Remove it from that scene. Nothing was deleted.",
    moved = "There were items %s. They were recreated next to the reference, %s.",
    moved_hint = " To have them in a group, put the reference in it and click Generate.",
    summary = "%d items: %d sources removed, %d created",
    scene_missing = "Scene not found.",
    no_reference = "No reference in the scene. Rename the source of the first item to the pattern "
        .. "'1 - text (REF)' (e.g. '01 - slides (REF)').",
    needs_text = "With files numbered at the end ('%s'), the reference needs a text, which names "
        .. "the sources: 1 - text (REF). Nothing was changed in this scene.",
    many_refs_detail = "%s: %s. Nothing was changed in this scene.",
    no_scenes = "No scene in the list.",
    deleted = "%d sources deleted.",
    switch_error = "Error while switching items: %s",
    no_sequence = "Scene not in the list or without a sequence: nothing to advance.",
    at_last = "Already at the last item.",
    at_first = "Already at the first item.",
    mark_error = "Error while marking the items: %s",
    previous_hotkey = "Sequence to Sources: previous item (preview scene)",
    next_hotkey = "Sequence to Sources: next item (preview scene)",
    clear_hotkey = "Sequence to Sources: clear trail",
    generate_hotkey = "Sequence to Sources: generate sources (preview scene)",
    generate_all_hotkey = "Sequence to Sources: generate sources (all listed scenes)",
    delete_hotkey = "Sequence to Sources: delete created sources (preview scene)",
    delete_all_hotkey = "Sequence to Sources: delete created sources (all listed scenes)",
    not_focused = "The preview scene is not in the list: nothing was done.",
    format_full = "02 - file name - text",
    renamed = "Renamed in OBS: '%s' -> '%s'. Scene list updated.",
    description = "<b>Sequence to Sources</b><br>Creates one source per numbered file in a "
        .. "folder, all in the same scene.<br>Requires OBS 30+. Back up your scene collection "
        .. "before the first use.",
    refs_warning = "⚠️ The scene <b>%s</b> has more than one reference (%s). Leave only one: "
        .. "until then, the script does not touch that scene.",
    usage = "In the scene, give the source of the first item a name in the pattern <b>1 - text "
        .. "(REF)</b> or <b>01 - text (REF)</b>. It may point to any numbered file (e.g. "
        .. "Slide5.JPG or 5 - Opening.mp4): the sequence starts from it. Add the scene name to "
        .. "the list below with the <b>+</b> button and click <b>Generate</b>. Sources from 2 on "
        .. "are deleted and recreated every time, hidden, right below the reference. The "
        .. "reference may sit loose in the scene or inside a group. Each scene has a single "
        .. "reference; for another sequence, use another scene.",
    list_label = "Scenes (type the scene name)",
    trail_option = "Mark the last items shown in their names (🔴 ⭕ ● •)",
    highlight_option = "Highlight the visible item in its name (👈)",
    generate_button = "✨  Generate all sources of the sequences",
    previous_button = "◀  Previous item",
    next_button = "Next item  ▶",
    hotkeys_info = "<b>Previous</b> and <b>next</b> act on the scene in the preview, if it is in "
        .. "the list. To use keys, open <b>Settings → Hotkeys</b> and type <b>Sequence to "
        .. "Sources</b> in the Filter field. The same keys work for all listed scenes.",
    delete_button = "❌  Delete created sources (from 2 on)",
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
    not_renamed = "Não renomeei '%s': '%s' já existe.",
    loose_in_scene = "soltos na cena",
    in_group = "no grupo '%s'",
    many_refs = "Mais de uma referência na cena; deixe só uma",
    not_added = "O OBS não adicionou a fonte '%s' à cena.",
    item_on_air = "'%s' está no ar. Ponha o item 1 ou outra cena no Programa e tente de novo.",
    used_elsewhere = "A fonte '%s', criada por este script, também está na cena '%s' e sumiria de "
        .. "lá. Tire a fonte daquela cena. Nada foi alterado nesta sequência.",
    used_elsewhere_delete = "A fonte '%s', criada por este script, também está na cena '%s' e "
        .. "sumiria de lá. Tire a fonte daquela cena. Nada foi apagado.",
    moved = "Havia itens %s. Eles foram recriados junto da referência, %s.",
    moved_hint = " Para tê-los num grupo, ponha a referência nele e clique em Gerar.",
    summary = "%d itens: %d fontes removidas, %d criadas",
    scene_missing = "Cena não encontrada.",
    no_reference = "Nenhuma referência na cena. Renomeie a fonte do primeiro item para o padrão "
        .. "'1 - texto (REF)' (ex.: '01 - slides (REF)').",
    needs_text = "Com o número no fim dos arquivos ('%s'), a referência precisa de um texto, que "
        .. "dá nome às fontes: 1 - texto (REF). Nada foi alterado nesta cena.",
    many_refs_detail = "%s: %s. Nada foi alterado nesta cena.",
    no_scenes = "Nenhuma cena na lista.",
    deleted = "%d fontes apagadas.",
    switch_error = "Erro ao trocar de item: %s",
    no_sequence = "Cena fora da lista ou sem sequência: nada a avançar.",
    at_last = "Já está no último item.",
    at_first = "Já está no primeiro item.",
    mark_error = "Erro ao marcar os itens: %s",
    previous_hotkey = "Sequence to Sources: item anterior (cena da pré-visualização)",
    next_hotkey = "Sequence to Sources: próximo item (cena da pré-visualização)",
    clear_hotkey = "Sequence to Sources: limpar rastro",
    generate_hotkey = "Sequence to Sources: gerar fontes (cena da pré-visualização)",
    generate_all_hotkey = "Sequence to Sources: gerar fontes (todas as cenas da lista)",
    delete_hotkey = "Sequence to Sources: apagar fontes criadas (cena da pré-visualização)",
    delete_all_hotkey = "Sequence to Sources: apagar fontes criadas (todas as cenas da lista)",
    not_focused = "A cena da pré-visualização não está na lista: nada foi feito.",
    format_full = "02 - nome do arquivo - texto",
    renamed = "Renomeada no OBS: '%s' -> '%s'. Lista de cenas atualizada.",
    description = "<b>Sequence to Sources</b><br>Cria uma fonte por arquivo numerado de uma "
        .. "pasta, todas na mesma cena.<br>Requer OBS 30+. Faça um backup da coleção de cenas "
        .. "antes do primeiro uso.",
    refs_warning = "⚠️ A cena <b>%s</b> tem mais de uma referência (%s). Deixe só uma: até lá, o "
        .. "script não mexe nessa cena.",
    usage = "Na cena, dê à fonte do primeiro item um nome no padrão <b>1 - texto (REF)</b> ou "
        .. "<b>01 - texto (REF)</b>. Ela pode apontar para qualquer arquivo numerado (ex.: "
        .. "Slide5.JPG ou 5 - Abertura.mp4): a sequência começa nele. Acrescente o nome da cena à "
        .. "lista abaixo com o botão <b>+</b> e clique em <b>Gerar</b>. As fontes de 2 em diante "
        .. "são apagadas e recriadas a cada vez, ocultas, logo abaixo da referência. A referência "
        .. "pode ficar solta na cena ou dentro de um grupo. Cada cena tem uma única referência; "
        .. "para outra sequência, use outra cena.",
    list_label = "Cenas (digite o nome da cena)",
    trail_option = "Marcar no nome os últimos itens mostrados (🔴 ⭕ ● •)",
    highlight_option = "Destacar no nome o item visível (👈)",
    generate_button = "✨  Gerar todas as fontes das sequências",
    previous_button = "◀  Item anterior",
    next_button = "Próximo item  ▶",
    hotkeys_info = "<b>Anterior</b> e <b>próximo</b> agem na cena da pré-visualização, se ela "
        .. "estiver na lista. Para usar teclas, abra <b>Configurações → Teclas de atalho</b> e "
        .. "digite <b>Sequence to Sources</b> no campo Procurar. As mesmas teclas valem para "
        .. "todas as cenas da lista.",
    delete_button = "❌  Apagar fontes criadas (da 2 em diante)",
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

-- Where the items of `container` (the scene or one of its groups) are, for the log
local function place(container)
    if not obs.obs_scene_is_group(container) then return MSG.loose_in_scene end
    return MSG.in_group:format(obs.obs_source_get_name(obs.obs_scene_get_source(container)))
end

-- --------------------------------------------------------------------------
-- Mark of the created sources (private settings: saved in the collection,
-- invisible to the user, survive renames)
-- --------------------------------------------------------------------------

local function mark(src, ref_name)
    set_private(src, { [SOURCES_KEY] = ref_name })
end

-- Name of the reference the source came from, or nil if it is not the script's
local function reference_of(src)
    local name = get_private(src, SOURCES_KEY)
    return name ~= "" and name or nil
end

-- --------------------------------------------------------------------------
-- Finding the reference and the files
-- --------------------------------------------------------------------------

-- List of { name, given, text, width, kind, file, problem, tip, container } of the
-- scene's references, top to bottom. The reference may sit loose in the scene or inside a
-- group; `container` is where it is, and where the sources created from it are put.
local function scene_references(scene)
    local r = {}
    local function read(container)
        for_each_item(container, function(item, src, name)
            if obs.obs_sceneitem_is_group(item) then
                read(obs.obs_sceneitem_group_get_scene(item))
                return
            end
            local given = given_name(src)
            local text, width = parse_reference(given)
            if not text or reference_of(src) or not kind_of(src) then return end
            local file, problem, tip = read_reference(src)
            table.insert(r, 1, { name = unmarked(name), given = given, text = text,
                                 width = width, kind = kind_of(src), file = file,
                                 problem = problem, tip = tip, container = container })
        end)
    end
    read(scene)
    return r
end

-- "'01 - a (REF)', '01 - b (REF)'", for the warnings about a scene with more than one
-- reference: the hotkeys, the trail and the item shown would be ambiguous in it
local function reference_names(refs)
    local names = {}
    for _, ref in ipairs(refs) do names[#names + 1] = "'" .. ref.name .. "'" end
    return table.concat(names, ", ")
end

-- Name of item k of the sequence: "02 - slides" or, with the description of the file,
-- in the format chosen. The problem mark comes right after the number because the OBS
-- source panel cuts off the end of long names.
local function source_name(ref, k, with_mark, description)
    local number = string.format("%0" .. ref.width .. "d", k)
    if with_mark then number = number .. PROBLEM_MARK end
    local text = ref.text ~= "" and " - " .. ref.text or ""
    if description then
        return described_name(number, description, number .. " - " .. description .. text)
    end
    return number .. text
end

-- Changes the name of the reference (see given_name)
local function show_reference_name(ref, name)
    local src = find_source(ref.name)
    if not src then return end
    show_name(src, name)
    obs.obs_source_release(src)
    trail.recheck()
end

-- --------------------------------------------------------------------------
-- Trail: marks on the last items shown
-- --------------------------------------------------------------------------

-- Items with their eye on, for the highlight: [scene] = names, one per line. Each
-- scene is noted when it is in the preview, which is when its source list shows.
local with_eye = {}
local VISIBLE_MARK = "   " .. HAND
-- { [name] = true } of references renamed out of the pattern: they lose the mark on
-- the next check, if the user left it in the new name
local former_references = {}

local function note_eyes(scene_name, names)
    local text = table.concat(names, "\n")
    if with_eye[scene_name] ~= text then
        with_eye[scene_name] = text
        trail.recheck()
    end
end

-- { [name] = true } of the sources visible in Program, including inside groups and
-- other scenes. In Studio Mode OBS puts a copy of the scene on air, so the reading is
-- done on what is being output, not on the listed scene.
local function visible_in_program()
    local names = {}
    local function walk(scene)
        for_each_item(scene, function(item, src, name)
            if not obs.obs_sceneitem_visible(item) then return end
            names[unmarked(name)] = true
            local inner = obs.obs_scene_from_source(src) or obs.obs_group_from_source(src)
            if inner then walk(inner) end
        end)
    end

    local output = obs.obs_get_output_source(0)   -- the transition, which holds the scene
    if not output then return names end
    local scene_src = obs.obs_transition_get_active_source(output)
    obs.obs_source_release(output)
    if not scene_src then return names end
    local ok, err = pcall(function()
        local scene = obs.obs_scene_from_source(scene_src)
        if scene then walk(scene) end
    end)
    obs.obs_source_release(scene_src)
    if not ok then abort(err) end
    return names
end

-- { [item name] = reference name } of the sequences in the listed scenes
local function listed_items()
    local owners = {}
    for _, scene_name in ipairs(cfg.scenes) do
        local scene_src = find_source(scene_name)
        local scene = scene_src and obs.obs_scene_from_source(scene_src)
        local refs = scene and scene_references(scene) or {}
        if #refs == 1 then   -- with several references the script does not touch the scene
            owners[refs[1].name] = refs[1].name
            for_each_item_with_groups(scene, function(_, src, name)
                local owner = reference_of(src)
                if owner then owners[unmarked(name)] = owner end
            end)
        end
        if scene_src then obs.obs_source_release(scene_src) end
    end
    return owners
end

-- Leaves the sources with the marks of { [name] = mark }, and the others without a
-- mark. Goes through all OBS sources to also clean those of scenes that left the list.
local function apply_marks(marks)
    local sources = obs.obs_enum_sources()
    if not sources then return end
    renaming = true
    local ok, err = pcall(function()
        for _, src in ipairs(sources) do
            local current = obs.obs_source_get_name(src)
            local clean = unmarked(current)
            local right = clean .. (marks[clean] or "")
            if current ~= right and (reference_of(src) or parse_reference(clean)
                                     or former_references[clean]) then
                obs.obs_source_set_name(src, right)
            end
        end
        former_references = {}
    end)
    renaming = false
    obs.source_list_release(sources)
    if not ok then abort(err) end
end

-- Removes the marks from the names (only on the UI thread); the next check puts back
-- the ones that apply
local function clear_marks()
    trail.cancel()
    apply_marks({})
    with_eye = {}
end

local function check_marks()
    local visible, list = {}, {}
    if cfg.trail then visible = visible_in_program() end
    for name in pairs(visible) do list[#list + 1] = name end
    table.sort(list)
    local now = table.concat(list, "\n")   -- "" with the trail off
    if not trail.changed(now) then return end

    local owners = listed_items()
    local marks = trail.show(list, owners)
    if cfg.highlight then
        local slot = cfg.trail and EMPTY_SLOT or ""
        for _, text in pairs(with_eye) do
            for name in text:gmatch("[^\n]+") do
                marks[name] = (marks[name] or slot) .. VISIBLE_MARK
            end
        end
    end
    for name in pairs(marks) do
        if not owners[name] then marks[name] = nil end   -- the scene left the list
    end
    trail.request(now, marks)   -- even without marks: there may be some saved in the collection
end

-- --------------------------------------------------------------------------
-- Removal and creation
-- --------------------------------------------------------------------------

-- { [name] = true } of the scene's sources, including in groups, created by the script
-- for this reference.
-- Includes leftovers whose reference is no longer in the scene (e.g. reference
-- renamed with the script unloaded).
local function created_sources(scene, ref_name)
    local present, owners, created, total = {}, {}, {}, 0
    for_each_item_with_groups(scene, function(_, src, name)
        present[name] = true
        owners[name] = reference_of(src)
    end)
    for name, owner in pairs(owners) do
        if name ~= ref_name and (owner == ref_name or not present[owner]) then
            created[name] = true
            total = total + 1
        end
    end
    return created, total
end

local function remove_sources(scene, names)
    local sources = {}
    for_each_item_with_groups(scene, function(item, src, name)
        if names[name] then
            sources[#sources + 1] = obs.obs_source_get_ref(src)
            obs.obs_sceneitem_remove(item)
        end
    end)
    renaming = true
    for _, src in ipairs(sources) do
        -- OBS may hold the source for another moment: changing the name frees the
        -- original at once, otherwise the new one would become "02 - slides 2".
        obs.obs_source_set_name(src, obs.obs_source_get_name(src) .. " (removed)")
        obs.obs_source_remove(src)
        obs.obs_source_release(src)
    end
    renaming = false
end

local function copy_item(from, to)
    local info = obs.obs_transform_info()
    get_info(from, info)
    set_info(to, info)
    local crop = obs.obs_sceneitem_crop()
    obs.obs_sceneitem_get_crop(from, crop)
    obs.obs_sceneitem_set_crop(to, crop)
    for _, pair in ipairs(ITEM_PROPS) do
        if obs[pair[1]] and obs[pair[2]] then obs[pair[2]](to, obs[pair[1]](from)) end
    end
end

-- Creates the source and puts it on layer `position` of the scene. OBS adds items
-- visible: the source only gets its file after being hidden, so that nothing flashes if
-- the scene is on air.
local function create_source(scene, ref_item, ref_name, name, file, position, k)
    local src = copy_source(obs.obs_sceneitem_get_source(ref_item), name, "")
    if not src then fail(MSG.not_created:format(name)) end

    local ok, err = pcall(function()
        mark(src, ref_name)
        set_private(src, { [NUMBER_KEY] = k, [NAME_KEY] = name })
        local item = obs.obs_scene_add(scene, src)
        if not item then fail(MSG.not_added:format(name)) end
        obs.obs_sceneitem_set_visible(item, false)   -- only item 1 stays visible
        obs.obs_sceneitem_set_order_position(item, position)
        copy_item(ref_item, item)
        local s = obs.obs_data_create()
        obs.obs_data_set_string(s, kind_of(src).file_key, file)
        obs.obs_source_update(src, s)
        obs.obs_data_release(s)
    end)
    if not ok then obs.obs_source_remove(src) end
    obs.obs_source_release(src)
    if not ok then abort(err) end
end

-- --------------------------------------------------------------------------
-- Processing a scene
-- --------------------------------------------------------------------------

-- Name of a source of `names` (created by the script in the scene) that is on air, or
-- nil. The others may be deleted with the scene on air: they are hidden. Outside Studio
-- Mode the selected scene is always the Program one, so it only counts if streaming,
-- recording or the virtual camera is on.
local function item_on_air(scene, names)
    if not (obs.obs_frontend_preview_program_mode_active()
            or obs.obs_frontend_streaming_active()
            or obs.obs_frontend_recording_active()
            or obs.obs_frontend_virtualcam_active()) then
        return nil
    end
    local visible, found = visible_in_program(), nil
    for_each_item_with_groups(scene, function(_, src, name)
        -- active: also during a transition
        if names[name] and (visible[unmarked(name)] or obs.obs_source_active(src)) then
            found = name
        end
    end)
    return found
end

-- Fails if one of `names` ({ [name] = true }), sources of the scene, cannot be deleted: it
-- is on air or also in another scene (`used_text`: what to say then)
local function check_removal(scene, scene_name, names, used_text)
    local live = item_on_air(scene, names)
    if live then fail(MSG.item_on_air:format(live)) end
    local source, where = find_use(names, { [scene_name] = true })
    if source then fail(used_text:format(source, where)) end
end

local function process_reference(scene_src, scene_name, ref)
    local context = scene_name .. " / " .. ref.name
    local ok, err = pcall(function()
        local scene = obs.obs_scene_from_source(scene_src)
        local ref_name = ref.name
        if ref.problem then fail(ref.problem) end
        local list = list_files(ref.file, ref.kind)
        local files, problems = list.files, list.problems
        if ref.text == "" and not list.described and #files > 1 then
            fail(MSG.needs_text:format(base_name(ref.file)))
        end

        local old, old_count = created_sources(scene, ref_name)
        check_removal(scene, scene_name, old, MSG.used_elsewhere)

        -- Source and scene names are unique in the whole of OBS
        local names, going = { with_description(ref.given, list.descriptions[1]) }, {}
        for k = 2, #files do
            names[k] = source_name(ref, k, problems[k] ~= nil, list.descriptions[k])
        end
        for name in pairs(old) do going[name] = true end
        going[ref_name] = true   -- its own name
        check_new_names(names, going)

        -- If the visible item is going to be deleted, the reference shows again. The
        -- ones not next to the reference (e.g. only they went into a group) change place.
        local show_reference, target, elsewhere = false, place(ref.container), {}
        for_each_item_with_groups(scene, function(item, _, name)
            if not old[name] then return end
            if obs.obs_sceneitem_visible(item) then show_reference = true end
            local here = place(obs.obs_sceneitem_get_scene(item))
            if here ~= target and not elsewhere[here] then
                elsewhere[here] = true
                elsewhere[#elsewhere + 1] = here
            end
        end)

        remove_sources(scene, old)
        trail.forget(ref_name)   -- the items may have changed
        show_reference_name(ref, names[1])
        ref_name = names[1]

        -- Always inserting at the reference's layer pushes up the reference and the
        -- ones already created: each source ends right below the previous one. All in
        -- the same place as the reference: loose in the scene or in its group.
        local ref_item = obs.obs_scene_find_source(ref.container, ref_name)
        if show_reference then obs.obs_sceneitem_set_visible(ref_item, true) end
        local position = item_index(ref.container, ref_item)
        for k = 2, #files do
            create_source(ref.container, ref_item, ref_name, names[k], files[k], position, k)
            if problems[k] then
                log(obs.LOG_WARNING, context, MSG.no_file:format(names[k], problems[k]))
            end
        end

        if #elsewhere > 0 then
            local msg = MSG.moved:format(table.concat(elsewhere, ", "), target)
            if not obs.obs_scene_is_group(ref.container) then msg = msg .. MSG.moved_hint end
            log(obs.LOG_WARNING, context, msg)
        end
        log_result(context, MSG.summary:format(#files, old_count, #files - 1), list, ref.tip)
    end)

    if not ok then report(context, err) end
end

local function process_scene(scene_name)
    local scene_src = find_source(scene_name)
    local scene = scene_src and obs.obs_scene_from_source(scene_src)
    if not scene then
        log(obs.LOG_ERROR, scene_name, MSG.scene_missing)
    else
        local refs = scene_references(scene)
        if #refs == 0 then
            log(obs.LOG_ERROR, scene_name, MSG.no_reference)
        elseif #refs > 1 then
            log(obs.LOG_ERROR, scene_name,
                MSG.many_refs_detail:format(MSG.many_refs, reference_names(refs)))
        else
            process_reference(scene_src, scene_name, refs[1])
        end
    end
    if scene_src then obs.obs_source_release(scene_src) end
end

-- Generates the sources of the scenes of `names` (default: all listed)
local function generate(names)
    if #cfg.scenes == 0 then
        log(obs.LOG_ERROR, nil, MSG.no_scenes)
        return
    end
    clear_marks()   -- from here on names are compared without the mark
    for _, name in ipairs(names or cfg.scenes) do process_scene(name) end
end

-- Deletes, without recreating, all sources created by the script in the scene
-- `quiet`: says nothing if there is nothing to delete
local function delete_from_scene(scene_name, quiet)
    local scene_src = find_source(scene_name)
    local ok, err = pcall(function()
        local scene = scene_src and obs.obs_scene_from_source(scene_src)
        if not scene then fail(MSG.scene_missing) end
        local created, total, owners, visible_owners = {}, 0, {}, {}
        for_each_item_with_groups(scene, function(item, src, name)
            local owner = reference_of(src)
            if not owner then return end
            created[name] = true
            owners[owner] = true
            total = total + 1
            if obs.obs_sceneitem_visible(item) then visible_owners[owner] = true end
        end)
        check_removal(scene, scene_name, created, MSG.used_elsewhere_delete)
        remove_sources(scene, created)
        for owner in pairs(owners) do trail.forget(owner) end
        for _, ref in ipairs(scene_references(scene)) do show_reference_name(ref, ref.given) end
        -- If the visible item was deleted, the reference shows again
        for_each_item_with_groups(scene, function(item, _, name)
            if visible_owners[name] then obs.obs_sceneitem_set_visible(item, true) end
        end)
        if total > 0 or not quiet then
            log(obs.LOG_INFO, scene_name, MSG.deleted:format(total))
        end
    end)
    if scene_src then obs.obs_source_release(scene_src) end
    if not ok then report(scene_name, err) end
end

-- Deletes the created sources of the scenes of `names` (default: all listed)
local function delete_created(names, quiet)
    if #cfg.scenes == 0 then
        log(obs.LOG_ERROR, nil, MSG.no_scenes)
        return
    end
    clear_marks()
    for _, name in ipairs(names or cfg.scenes) do delete_from_scene(name, quiet) end
end

-- --------------------------------------------------------------------------
-- Navigation: previous / next item in the preview scene
-- --------------------------------------------------------------------------

-- Items of the scene and of its groups, bottom to top (a group's right after it).
-- Returns the items and the OBS lists, which the caller releases with
-- sceneitem_list_release.
local function scene_items(scene)
    local all, lists = {}, {}
    local function read(container)
        local items = obs.obs_scene_enum_items(container)
        if not items then return end
        lists[#lists + 1] = items
        for _, item in ipairs(items) do
            all[#all + 1] = item
            if obs.obs_sceneitem_is_group(item) then
                read(obs.obs_sceneitem_group_get_scene(item))
            end
        end
    end
    read(scene)
    return all, lists
end

-- Identifies the item between timer ticks. The id is only unique within the scene or
-- the group, so the name of where the item is goes along.
local function item_key(item)
    local where = obs.obs_scene_get_source(obs.obs_sceneitem_get_scene(item))
    return obs.obs_source_get_name(where) .. "#" .. tostring(obs.obs_sceneitem_get_id(item))
end

-- Position of the item in the sequence, by the number noted when it was created or, if
-- there is none, by the one at the start of its name ("07 - slides" -> 7). Navigation
-- follows that number, not the order of the source list: an item moved out of place in the
-- list (Ctrl + Up, for example) is still shown in its turn. Without a number, it goes to
-- the end, in list order.
local function item_number(src, name)
    local number = get_private(src, NUMBER_KEY, obs.obs_data_get_int)
    return number > 0 and number or tonumber(unmarked(name):match("^%s*(%d+)"))
end

-- Sequence of the scene, in a list: { name = reference name, items = { at 1, at 2, ... },
-- current = index of the first visible one or nil }. Empty if the scene has no
-- reference or more than one; the second value returned is true in that case.
-- `items` comes from scene_items.
local function scene_sequences(scene, items)
    local sequences, by_ref = {}, {}
    local refs = scene_references(scene)
    if #refs > 1 then return sequences, true end
    for _, ref in ipairs(refs) do
        local seq = { name = ref.name, items = {} }
        sequences[#sequences + 1] = seq
        by_ref[ref.name] = seq
    end
    if #sequences == 0 then return sequences, false end
    local order = {}   -- [item] = { number, position in the list }, for sorting
    for i = #items, 1, -1 do
        local src = obs.obs_sceneitem_get_source(items[i])
        local name = obs.obs_source_get_name(src)
        local seq = by_ref[reference_of(src) or unmarked(name)]
        if seq then
            seq.items[#seq.items + 1] = items[i]
            order[items[i]] = { item_number(src, name) or math.huge, #seq.items }
        end
    end
    for _, seq in ipairs(sequences) do
        table.sort(seq.items, function(a, b)
            local oa, ob = order[a], order[b]
            if oa[1] ~= ob[1] then return oa[1] < ob[1] end
            return oa[2] < ob[2]
        end)
        for i, item in ipairs(seq.items) do
            if obs.obs_sceneitem_visible(item) then seq.current = i break end
        end
    end
    return sequences, false
end

-- Leaves only item `target` of the sequence visible
local function show_only(seq, target)
    -- Shows before hiding, so that there is no instant without an item
    if not obs.obs_sceneitem_visible(seq.items[target]) then
        obs.obs_sceneitem_set_visible(seq.items[target], true)
    end
    for i, item in ipairs(seq.items) do
        if i ~= target and obs.obs_sceneitem_visible(item) then
            obs.obs_sceneitem_set_visible(item, false)
        end
    end
end

local function in_list(scene_name)
    for _, name in ipairs(cfg.scenes) do
        if name == scene_name then return true end
    end
    return false
end

-- Calls f(scene_name, sequences, many_refs) for the preview scene; if it is not in the
-- script's list, sequences comes empty
local function with_target_scene(f)
    local scene_src = target_scene()
    if not scene_src then return end
    local scene_name = unmarked(obs.obs_source_get_name(scene_src))
    local scene = in_list(scene_name) and obs.obs_scene_from_source(scene_src)
    local items, lists = {}, {}
    local ok, err = pcall(function()
        local sequences, many = {}, false
        if scene then
            items, lists = scene_items(scene)
            sequences, many = scene_sequences(scene, items)
        end
        f(scene_name, sequences, many)
    end)
    for _, list in ipairs(lists) do obs.sceneitem_list_release(list) end
    obs.obs_source_release(scene_src)
    if not ok then log(obs.LOG_ERROR, scene_name, MSG.switch_error:format(tostring(err))) end
end

-- Shows the item `step` positions ahead (1 = next, -1 = previous)
local function navigate(step)
    with_target_scene(function(scene_name, sequences, many)
        local seq = sequences[1]
        if many then
            log(obs.LOG_INFO, scene_name, MSG.many_refs .. ".")
            return
        end
        if not seq then
            -- Informational only: a warning could open the log window live
            log(obs.LOG_INFO, scene_name, MSG.no_sequence)
            return
        end
        local total = #seq.items
        if not seq.current then show_only(seq, step > 0 and 1 or total) return end
        local target = seq.current + step
        if target < 1 or target > total then   -- stops at the ends: does not wrap around
            log(obs.LOG_INFO, scene_name, target > total and MSG.at_last or MSG.at_first)
            return
        end
        show_only(seq, target)
    end)
end

-- Eye turned on by hand: hides the other items of the same sequence.
-- Compares the scene with the last look, instead of reacting to the "item_visible"
-- signal: the signal would come through the UI thread and, coinciding with a hotkey,
-- one would wait for the other and OBS would freeze.
local last_look = nil      -- { scene = name, visible = { [item key] = true } }

local function check_eyes()
    with_target_scene(function(scene_name, sequences)
        if #sequences == 0 then last_look = nil return end   -- includes scenes off the list
        -- When entering a scene, or when it comes back to the list, only takes note: there
        -- is no way to tell which item was turned on now
        local before = last_look and last_look.scene == scene_name and last_look.visible
        local visible, names = {}, {}
        for _, seq in ipairs(sequences) do
            if before then
                for i, item in ipairs(seq.items) do
                    if obs.obs_sceneitem_visible(item) and not before[item_key(item)] then
                        show_only(seq, i)
                        break
                    end
                end
            end
            local had, has = false, false   -- some item visible: before, now
            for _, item in ipairs(seq.items) do
                local key = item_key(item)
                if before and before[key] then had = true end
                if obs.obs_sceneitem_visible(item) then
                    visible[key], has = true, true
                    local src = obs.obs_sceneitem_get_source(item)
                    names[#names + 1] = unmarked(obs.obs_source_get_name(src))
                end
            end
            if had and not has then   -- turned off the eye of the only visible one: clears
                trail.forget(seq.name)
            end
        end
        last_look = { scene = scene_name, visible = visible }
        note_eyes(scene_name, names)
    end)
end

local function check()
    if paused then return end
    check_eyes()
    local ok, err = pcall(check_marks)
    if not ok then log(obs.LOG_ERROR, nil, MSG.mark_error:format(tostring(err))) end
end

local function on_event(event)
    if is_leaving_collection(event) then
        trail.clear()
        trail.cancel()
        paused, last_look, pending_action = true, nil, nil
    elseif is_collection_ready(event) then
        paused = false
        trail.recheck()
    end
end

-- Runs the action of a hotkey on the preview scene (outside Studio Mode, the current
-- one) or, with `all`, on all listed scenes. The other sequence script may share the delete
-- key: whoever has nothing to delete stays silent, so that only the one that acted (or
-- refused) speaks.
local function run_action(action, all)
    local names = cfg.scenes
    if not all then
        local name = unmarked(take_name(target_scene()))
        if not in_list(name) then
            if action ~= "delete" then
                log(obs.LOG_INFO, name ~= "" and name or nil, MSG.not_focused)
            end
            return
        end
        names = { name }
    end
    if action == "generate" then generate(names) else delete_created(names, true) end
end

local HOTKEYS = {   -- the names never change
    { key = "generate_hotkey", name = "sequence_to_sources.generate_hotkey",
      action = requests("generate"), text = "generate_hotkey" },
    { key = "generate_all_hotkey", name = "sequence_to_sources.generate_all_hotkey",
      action = requests("generate", true), text = "generate_all_hotkey" },
    { key = "delete_hotkey", name = "sequence_to_sources.delete_hotkey",
      action = requests("delete"), text = "delete_hotkey" },
    { key = "delete_all_hotkey", name = "sequence_to_sources.delete_all_hotkey",
      action = requests("delete", true), text = "delete_all_hotkey" },
    { key = "previous_hotkey", name = "sequence_to_sources.previous_hotkey",
      action = function() navigate(-1) end, text = "previous_hotkey" },
    { key = "next_hotkey", name = "sequence_to_sources.next_hotkey",
      action = function() navigate(1) end, text = "next_hotkey" },
    { key = "clear_trail_hotkey", name = "sequence_to_sources.clear_trail_hotkey",
      action = trail.clear, text = "clear_hotkey" },
}

-- --------------------------------------------------------------------------
-- Reading and writing the configuration
-- --------------------------------------------------------------------------

local function apply_config(settings)
    apply_common_config(settings, HOTKEYS)
    cfg.scenes = read_lines(settings)
    cfg.highlight = obs.obs_data_get_bool(settings, HIGHLIGHT_KEY)
    with_eye = {}
end

-- --------------------------------------------------------------------------
-- Renaming scenes and sources in OBS
-- --------------------------------------------------------------------------

-- Name of a created source when the text of its reference changes, or nil if it stays:
--   "02 - talk"             -> "02 - event"
--   "02 - Interview - talk" -> "02 - Interview - event" or, without a text, "02 - Interview"
local function name_with_text(name, old_text, new_text)
    local tail = " - " .. old_text
    if old_text == "" or name:sub(-#tail) ~= tail then return nil end
    local start = name:sub(1, -#tail - 1)
    if not start:match("^%d+") then return nil end
    if new_text ~= "" then return start .. " - " .. new_text end
    return start:match("^%d+ %- ") and start or nil   -- only the number would be left
end

-- Gives a created source (`current`: its name in OBS, maybe with a mark) the new text of
-- its reference, unless the user renamed it or the name is taken
local function rename_created(current, old_text, new_text)
    local name = unmarked(current)
    local target = name_with_text(name, old_text, new_text)
    local src = target and obs.obs_get_source_by_name(current)
    if not src then return end
    local noted = get_private(src, NAME_KEY)   -- "" if created by a version without it
    if noted == "" or noted == name then
        local existing = find_source(target)
        if existing then
            obs.obs_source_release(existing)
            log(obs.LOG_WARNING, nil, MSG.not_renamed:format(name, target))
        else
            renaming = true
            obs.obs_source_set_name(src, target .. current:sub(#name + 1))
            renaming = false
            set_private(src, { [NAME_KEY] = target })
            trail.rename(name, target)
        end
    end
    obs.obs_source_release(src)
end

-- The source `ref` was called `old` and is now `new` (without the marks, which its name in
-- OBS may still have). If it is a reference, the created sources stay tied to it, and its
-- new text goes to their names.
local function follow_reference(ref, old, new)
    local created = {}
    for_each_scene(function(scene)
        for_each_item_with_groups(scene, function(_, src, name)
            if reference_of(src) == old then
                mark(src, new)
                created[#created + 1] = name
            end
        end)
    end)
    if #created == 0 then return end
    local old_text = parse_reference(given_name(ref, old))
    local new_text = parse_reference(given_name(ref, new))
    if not old_text or not new_text or old_text == new_text then return end
    for _, name in ipairs(created) do rename_created(name, old_text, new_text) end
end

local function on_rename(cd)
    if renaming or not config then return end
    local old, new = rename_names(cd)
    if not old or not new then return end
    if old == new then   -- only the mark changed
        trail.recheck()
        return
    end

    local ok, err = pcall(function()
        follow_reference(obs.calldata_source(cd, "source"), old, new)
        trail.rename(old, new)
        trail.recheck()   -- the new name may have come without the mark
        with_eye = {}
        if parse_reference(old) then former_references[new] = true end

        if not rename_in_list(config, old, new) then return end
        apply_config(config)
        log(obs.LOG_INFO, nil, MSG.renamed:format(old, new))
    end)
    if not ok then log(obs.LOG_ERROR, nil, MSG.rename_error:format(tostring(err))) end
end

-- --------------------------------------------------------------------------
-- Interface and script life cycle
-- --------------------------------------------------------------------------

function script_defaults(settings)
    set_common_defaults(settings)
    obs.obs_data_set_default_bool(settings, HIGHLIGHT_KEY, true)
end

-- Warning on screen about listed scenes with more than one reference
local function update_refs_warning(props)
    local sentences = {}
    for _, scene_name in ipairs(cfg.scenes) do
        local scene_src = find_source(scene_name)
        local scene = scene_src and obs.obs_scene_from_source(scene_src)
        local refs = scene and scene_references(scene) or {}
        if scene_src then obs.obs_source_release(scene_src) end
        if #refs > 1 then
            sentences[#sentences + 1] = MSG.refs_warning:format(scene_name, reference_names(refs))
        end
    end
    return set_warning(props, "refs_warning", table.concat(sentences, "<br>"))
end

function script_properties()
    local props = obs.obs_properties_create()
    add_language_option(props)   -- first: whoever does not read the language finds it
    obs.obs_properties_add_text(props, "usage_info", label("usage_info", "usage"),
                                obs.OBS_TEXT_INFO)
    add_list(props, config, update_refs_warning)
    add_warning(props, "refs_warning")
    update_refs_warning(props)
    redraw_with("refs_warning", function(_, ps) update_refs_warning(ps) end)
    add_format_option(props)
    add_trail_option(props)
    obs.obs_properties_add_bool(props, HIGHLIGHT_KEY, label(HIGHLIGHT_KEY, "highlight_option"))
    obs.obs_properties_add_button(props, "generate", label("generate", "generate_button"),
        function(ps)
            generate()
            update_warning(ps, config)
            update_refs_warning(ps)
            return true
        end)
    obs.obs_properties_add_button(props, "previous", label("previous", "previous_button"),
                                  function() navigate(-1) return false end)
    obs.obs_properties_add_button(props, "next", label("next", "next_button"),
                                  function() navigate(1) return false end)
    obs.obs_properties_add_text(props, "hotkeys_info", label("hotkeys_info", "hotkeys_info"),
                                obs.OBS_TEXT_INFO)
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
    obs.timer_add(check, INTERVAL_MS)
    obs.signal_handler_connect(obs.obs_get_signal_handler(), "source_rename", on_rename)
end

function script_unload()
    obs.signal_handler_disconnect(obs.obs_get_signal_handler(), "source_rename", on_rename)
    if not paused then clear_marks() end   -- script removed or reloaded
end

-- Called by OBS on the UI thread, when saving the collection
function script_save(settings)
    save_hotkeys(settings, HOTKEYS)
    local action, all = take_action()
    if action and not paused then run_action(action, all) end
    local marks = not paused and trail.take()
    if marks then apply_marks(marks) end
end

function script_update(settings)
    apply_config(settings)
end
