-- ============================================================================
-- DrunkenGoddessHelper - UE4SS v4.0.0 In-Game Plugin for PUKEY GODDESS SHOT TRICK
-- Features:
--   - 酒杯明牌透视 (3D Glass Native Reveal + Live Data)
--   - 精细化双方醉酒度控制 (Player & Bartender Precision Alcohol Control)
--   - 局外养成一键拉满 (Level, Coins, LP, Max Alcohol, Save)
--   - 地狱99场对决胜场跳转 (Challenge Mode Unlock & Round Jump)
--   - 酒单与酒诡卡控制 (Free Reroll, Drink Injector, Trick Card Injector/Rank)
--   - 隐藏剧情进度面板 (11 Endings, Story Flags, Key Items, Paintings, Souls)
-- ============================================================================

local json = require("json")

-- Resolve portable mod root directory from this script's path
local function get_mod_dir()
    local src = debug.getinfo(1, "S").source or ""
    if src:sub(1, 1) == "@" then src = src:sub(2) end
    src = src:gsub("\\", "/")
    -- Strip /Scripts/main.lua -> mod root
    local dir = src:match("^(.*)/[Ss]cripts/[^/]+$")
    return dir or "Mods/DrunkenGoddessHelper"
end

local MOD_DIR = get_mod_dir()
local IPC_DIR = MOD_DIR .. "/ipc"
local STATE_TMP = IPC_DIR .. "/state.tmp"
local STATE_FILE = IPC_DIR .. "/state.json"
local CMD_FILE = IPC_DIR .. "/cmd.json"
local PANEL_EXE = MOD_DIR .. "/panel/DrunkenGoddessPanel.exe"

-- Ensure ipc folder exists
pcall(function()
    local win_ipc = IPC_DIR:gsub("/", "\\")
    os.execute('mkdir "' .. win_ipc .. '" >nul 2>&1')
end)

-- Official 15 cultures supported by PUKEY GODDESS SHOT TRICK
-- (Matches /Script/Bacchus.Default__BCS_DeveloperSettings_UserSettings.SupportedLanguages order)
local SUPPORTED_CULTURES = {
    [0]  = "en",
    [1]  = "ja",
    [2]  = "zh-Hans",
    [3]  = "zh-Hant",
    [4]  = "ko",
    [5]  = "ru",
    [6]  = "fr",
    [7]  = "de",
    [8]  = "es-ES",
    [9]  = "es-419",
    [10] = "it",
    [11] = "pt-BR",
    [12] = "pl",
    [13] = "tr",
    [14] = "th",
}

-- Plugin persistent runtime toggles & status
local State = {
    reveal_glasses = true,      -- Feature 1: default ON for instant value
    lock_player_zero = false,   -- Feature 2: lock player alcohol to 0
    free_reroll = false,        -- Feature 6: unlimited free drink deck reroll
    game_culture = "",          -- Live UE5 active culture (synced to overlay panel)
    last_msg = "Plugin ready (F1/Insert to toggle panel)",
    last_status_key = "status_ready",
    last_status_args = {},
    last_cmd_seq = 0,
    hooks_installed = false,
    panel_launched = false,
    catalog_dirty = true,
    cached_drinks = {},
    cached_skills = {},
    cached_key_items = {},
    cached_escape_souls = {},
}

local function log(msg)
    print("[DrunkenGoddessHelper] " .. tostring(msg) .. "\n")
end

local function set_status(key, args, fallback_msg)
    State.last_status_key = tostring(key or "status_ready")
    local clean_args = {}
    if type(args) == "table" then
        for i = 1, #args do
            clean_args[i] = tostring(args[i] or "")
        end
    end
    State.last_status_args = clean_args
    State.last_msg = tostring(fallback_msg or key or "")
    log(State.last_msg)
end

-- ============================================================================
-- Safe UE4SS Reflection Helpers
-- ============================================================================
local function is_valid(obj)
    if obj == nil then return false end
    local ok, res = pcall(function() return obj:IsValid() end)
    return ok and res == true
end

local function safe_text(ftext)
    if ftext == nil then return "" end
    local ok, s = pcall(function() return ftext:ToString() end)
    if ok and type(s) == "string" then return s end
    return ""
end

local function safe_name(fname)
    if fname == nil then return "" end
    local ok, s = pcall(function() return fname:ToString() end)
    if ok and type(s) == "string" then return s end
    return ""
end

local function safe_str(val)
    if val == nil then return "" end
    if type(val) == "string" then return val end
    local ok, s = pcall(function() return val:ToString() end)
    if ok and type(s) == "string" then return s end
    local ok2, inner = pcall(function() return val:get() end)
    if ok2 then
        if type(inner) == "string" then return inner end
        local ok3, s3 = pcall(function() return inner:ToString() end)
        if ok3 and type(s3) == "string" then return s3 end
    end
    return ""
end

local function safe_get(obj, prop, default)
    if not is_valid(obj) then return default end
    local ok, val = pcall(function() return obj[prop] end)
    if ok and val ~= nil then return val end
    return default
end

local function safe_call(obj, fn_name, ...)
    if not is_valid(obj) then return false, nil end
    local argc = select("#", ...)
    local args = { ... }
    local ok, res = pcall(function()
        return obj[fn_name](obj, table.unpack(args, 1, argc))
    end)
    return ok, res
end

local function find_subsystem(class_name)
    local ok, obj = pcall(FindFirstOf, class_name)
    if ok and is_valid(obj) then return obj end
    return nil
end

local function get_subsystems()
    local main_game = find_subsystem("BCS_MainGameSubsystem")
    local progress = find_subsystem("BCS_PlayerProgressSubsystem")
    local soul = find_subsystem("BCS_SoulSubsystem")
    local search = find_subsystem("BCS_SearchModeSubsystem")
    return main_game, progress, soul, search
end

local function detect_game_culture()
    local culture = ""

    -- Layer 1: UKismetInternationalizationLibrary (engine source of truth for FText)
    pcall(function()
        local intl = StaticFindObject("/Script/Engine.Default__KismetInternationalizationLibrary")
        if is_valid(intl) then
            local ok_c, cval = safe_call(intl, "GetCurrentLanguage")
            if ok_c then culture = safe_str(cval) end
            if culture == "" then
                local ok_c2, cval2 = safe_call(intl, "GetCurrentCulture")
                if ok_c2 then culture = safe_str(cval2) end
            end
        end
    end)

    -- Layer 2: UBCS_UserSettingsSubsystem:GetCurrentLanguageIndex() -> SupportedLanguages
    if culture == "" then
        pcall(function()
            local us = find_subsystem("BCS_UserSettingsSubsystem")
            if is_valid(us) then
                local ok_idx, idx = safe_call(us, "GetCurrentLanguageIndex")
                if ok_idx and type(idx) == "number" then
                    if SUPPORTED_CULTURES[idx] then
                        culture = SUPPORTED_CULTURES[idx]
                    end
                end
                if culture == "" then
                    local ok_def, dval = safe_call(us, "GetDefaultCulture")
                    if ok_def then culture = safe_str(dval) end
                end
            end
        end)
    end

    -- Layer 3: UBCS_SystemSaveGame.CultureName
    if culture == "" then
        pcall(function()
            local sys_save = FindFirstOf("BCS_SystemSaveGame")
            if is_valid(sys_save) then
                culture = safe_str(safe_get(sys_save, "CultureName", nil))
            end
        end)
    end

    if culture ~= "" and culture ~= State.game_culture then
        log("Detected game culture change: '" .. tostring(State.game_culture) .. "' -> '" .. culture .. "'")
        State.game_culture = culture
        State.catalog_dirty = true
    end
    return State.game_culture
end

-- ============================================================================
-- Catalog Discovery (Drinks, Trick Cards, Key Items, Escape Souls)
-- ============================================================================
local function refresh_catalogs(main_game, progress, soul)
    -- Drinks
    local drink_map = {}
    local function add_drink_asset(asset)
        if not is_valid(asset) then return end
        local id = safe_get(asset, "DrinkID", nil)
        if type(id) ~= "number" or id <= 0 then return end
        if drink_map[id] then return end
        local name = safe_text(safe_get(asset, "DrinkName", nil))
        if name == "" then name = safe_name(asset:GetFName()) end
        drink_map[id] = {
            id = id,
            name = name,
            alcohol = safe_get(asset, "Alcohol", 0),
            is_special = safe_get(asset, "bIsSpecial", false) == true,
            unlocked = false,
            obj_name = safe_name(asset:GetFName()),
        }
    end

    if is_valid(progress) then
        pcall(function()
            progress.DrinkCache:ForEach(function(k, v)
                add_drink_asset(v:get())
            end)
        end)
    end
    pcall(function()
        local all = FindAllOf("BCS_DrinkDataAsset")
        if all then
            for _, a in ipairs(all) do
                if is_valid(a) and not string.find(a:GetFullName(), "Default__", 1, true) then
                    add_drink_asset(a)
                end
            end
        end
    end)

    -- Mark unlocked drinks
    if is_valid(progress) then
        pcall(function()
            progress.UnlockedDrinks:ForEach(function(_, elem)
                local d = elem:get()
                if is_valid(d) then
                    local id = safe_get(d, "DrinkID", 0)
                    if drink_map[id] then drink_map[id].unlocked = true end
                end
            end)
        end)
    end

    local drinks_list = {}
    for _, v in pairs(drink_map) do drinks_list[#drinks_list + 1] = v end
    table.sort(drinks_list, function(a, b) return a.id < b.id end)
    if #drinks_list > 0 then State.cached_drinks = drinks_list end

    -- Player Skill Items (Trick Cards) - exclude FamSkillItemDataAsset
    local skill_map = {}
    local function add_skill_asset(asset)
        if not is_valid(asset) then return end
        local full = ""
        pcall(function() full = asset:GetFullName() end)
        if string.find(full, "Default__", 1, true) then return end
        if string.find(full, "FamSkill", 1, true) then return end
        local id = safe_get(asset, "SkillItemID", nil)
        if type(id) ~= "number" or id <= 0 then return end
        if skill_map[id] then return end
        local name = safe_text(safe_get(asset, "ItemName", nil))
        if name == "" then name = safe_name(asset:GetFName()) end
        local rank = 1
        if is_valid(progress) then
            local ok_r, r = safe_call(progress, "GetSkillRank", id)
            if ok_r and type(r) == "number" then rank = r end
        end
        skill_map[id] = {
            id = id,
            name = name,
            is_special = safe_get(asset, "bIsSpecial", false) == true,
            req_alcohol = safe_get(asset, "RequiredAlcohol", 0),
            rank = rank,
            obj_name = safe_name(asset:GetFName()),
        }
    end

    if is_valid(progress) then
        pcall(function()
            progress.SkillItemCache:ForEach(function(k, v)
                add_skill_asset(v:get())
            end)
        end)
    end
    pcall(function()
        local all = FindAllOf("BCS_SkillItemDataAsset")
        if all then
            for _, a in ipairs(all) do add_skill_asset(a) end
        end
    end)

    local skills_list = {}
    for _, v in pairs(skill_map) do skills_list[#skills_list + 1] = v end
    table.sort(skills_list, function(a, b) return a.id < b.id end)
    if #skills_list > 0 then State.cached_skills = skills_list end

    -- Key Items
    local key_list = {}
    if is_valid(soul) then
        pcall(function()
            soul.KeyItemCache:ForEach(function(k, v)
                local asset = v:get()
                if is_valid(asset) then
                    local kid = safe_name(k:get())
                    local kname = safe_text(safe_get(asset, "KeyItemName", nil))
                    if kname == "" then kname = kid end
                    key_list[#key_list + 1] = { id = kid, name = kname }
                end
            end)
        end)
    end
    if #key_list > 0 then
        table.sort(key_list, function(a, b) return a.id < b.id end)
        State.cached_key_items = key_list
    end

    -- Escape special souls (受诅咒之魂 etc.) from MainGameRule
    local rule = nil
    if is_valid(progress) then rule = safe_get(progress, "MainGameRule", nil) end
    if not is_valid(rule) and is_valid(main_game) then rule = safe_get(main_game, "MainGameRule", nil) end
    if is_valid(rule) then
        local esc = {}
        pcall(function()
            rule.EscapeSpecialSouls:ForEach(function(_, elem)
                local soft = elem:get()
                local s = ""
                pcall(function() s = soft:ToString() end)
                if s ~= "" then esc[#esc + 1] = s end
            end)
        end)
        if #esc > 0 then State.cached_escape_souls = esc end
    end

    State.catalog_dirty = false
end

local function find_drink_asset_by_id(progress, drink_id)
    local found = nil
    if is_valid(progress) then
        pcall(function()
            progress.DrinkCache:ForEach(function(k, v)
                if k:get() == drink_id and is_valid(v:get()) then
                    found = v:get()
                end
            end)
        end)
    end
    if is_valid(found) then return found end
    pcall(function()
        local all = FindAllOf("BCS_DrinkDataAsset")
        if all then
            for _, a in ipairs(all) do
                if is_valid(a) and safe_get(a, "DrinkID", -1) == drink_id
                   and not string.find(a:GetFullName(), "Default__", 1, true) then
                    found = a
                    break
                end
            end
        end
    end)
    return found
end

local function find_skill_asset_by_id(progress, skill_id)
    local found = nil
    if is_valid(progress) then
        pcall(function()
            progress.SkillItemCache:ForEach(function(k, v)
                if k:get() == skill_id and is_valid(v:get()) then
                    found = v:get()
                end
            end)
        end)
    end
    if is_valid(found) then return found end
    pcall(function()
        local all = FindAllOf("BCS_SkillItemDataAsset")
        if all then
            for _, a in ipairs(all) do
                if is_valid(a) and safe_get(a, "SkillItemID", -1) == skill_id
                   and not string.find(a:GetFullName(), "Default__", 1, true)
                   and not string.find(a:GetFullName(), "FamSkill", 1, true) then
                    found = a
                    break
                end
            end
        end
    end)
    return found
end

local function sync_hand_cards_ui(mg, progress)
    -- 1. Sync 2D UMG HandCardsWidget (actual in-battle card selection UI)
    local items = {}
    if is_valid(progress) then
        pcall(function()
            progress.CurrentSkillItems:ForEach(function(_, elem)
                local sk = elem:get()
                if is_valid(sk) then
                    items[#items + 1] = sk
                end
            end)
        end)
    end

    local targets = {}
    local seen = {}
    local function add_target(w)
        if not is_valid(w) then return end
        local full = ""
        pcall(function() full = w:GetFullName() end)
        if string.find(full, "Default__", 1, true) then return end
        local key = full
        pcall(function()
            local addr = w:GetAddress()
            if addr ~= nil then key = tostring(addr) end
        end)
        if seen[key] then return end
        local ok_vp, in_vp = safe_call(w, "IsInViewport")
        local ok_vis, vis = safe_call(w, "IsVisible")
        if not (ok_vp and in_vp == true) and not (ok_vis and vis == true) then
            return
        end
        seen[key] = true
        targets[#targets + 1] = { widget = w, name = full }
    end

    if is_valid(mg) then
        local director = safe_get(mg, "MainGameDirector", nil)
        if is_valid(director) then
            add_target(safe_get(director, "HandCardsWidget", nil))
        end
    end

    pcall(function()
        local all = FindAllOf("BCS_HandCardsWidget")
        if all then
            for _, w in ipairs(all) do
                add_target(w)
            end
        end
    end)

    local synced = 0
    for _, entry in ipairs(targets) do
        local hcw = entry.widget
        local arg_copy = {}
        for i = 1, #items do arg_copy[i] = items[i] end
        local ok, err = safe_call(hcw, "SyncHandCards", arg_copy)
        if not ok and is_valid(progress) then
            log("SyncHandCards(table) failed (" .. tostring(err) .. "), retrying with CurrentSkillItems TArray")
            local cur_arr = safe_get(progress, "CurrentSkillItems", nil)
            if cur_arr ~= nil then
                ok, err = safe_call(hcw, "SyncHandCards", cur_arr)
            end
        end
        if ok then
            synced = synced + 1
            if safe_get(hcw, "bDiscardMode", false) == true then
                safe_call(hcw, "RefreshDiscardVisuals")
            end
        else
            log("SyncHandCards failed on " .. tostring(entry.name) .. ": " .. tostring(err))
        end
    end

    if #targets > 0 then
        log("Synced HandCardsWidget (" .. tostring(synced) .. "/" .. tostring(#targets) .. "), cards=" .. tostring(#items))
    end

    -- 2. Keep legacy/3D SkillItemPlacementHandler in sync if present
    if is_valid(mg) then
        local sph = safe_get(mg, "SkillItemPlacementHandler", nil)
        if is_valid(sph) then
            safe_call(sph, "Place")
            safe_call(sph, "OnHandRearranged")
        end
    end
end

-- ============================================================================
-- Feature 1: Native 3D Glass Reveal + Info Reader
-- ============================================================================
local function reveal_single_glass(glass)
    if not is_valid(glass) then return false end
    local opened = safe_get(glass, "bIsOpenedToPlayer", false)
    if opened then return true end

    local ok, err = safe_call(glass, "OpenToPlayer", false, nil)
    if not ok then
        local ok_inv, inv = pcall(CreateInvalidObject)
        if ok_inv then
            ok, err = safe_call(glass, "OpenToPlayer", false, inv)
        end
    end
    if not ok then
        if not State.open_err_logged then
            State.open_err_logged = true
            log("OpenToPlayer failed: " .. tostring(err))
        end
        return false
    end
    State.open_err_logged = false
    pcall(function() glass.bIsKnownToPlayer = true end)
    return true
end

local function close_unselected_glasses(main_game)
    if not is_valid(main_game) then return end
    local handler = safe_get(main_game, "GlassPlacementHandler", nil)
    if not is_valid(handler) then return end

    pcall(function()
        handler.GlassesOnBoard:ForEach(function(_, elem)
            local glass = elem:get()
            if is_valid(glass) then
                local opened = safe_get(glass, "bIsOpenedToPlayer", false)
                local selected = safe_get(glass, "SelectedBy", nil)
                if opened and not is_valid(selected) then
                    safe_call(glass, "CloseFromPlayer")
                end
            end
        end)
    end)
end

local function enforce_reveal_glasses(main_game)
    if not State.reveal_glasses then return end
    if not is_valid(main_game) then return end
    local handler = safe_get(main_game, "GlassPlacementHandler", nil)
    if not is_valid(handler) then return end

    pcall(function()
        handler.GlassesOnBoard:ForEach(function(_, elem)
            local glass = elem:get()
            if is_valid(glass) then
                reveal_single_glass(glass)
            end
        end)
    end)
end

local function collect_glasses_info(main_game)
    local result = json.empty_array()
    if not is_valid(main_game) then return result end
    local handler = safe_get(main_game, "GlassPlacementHandler", nil)
    if not is_valid(handler) then return result end

    local _, left_g = safe_call(handler, "GetGlassLeft")
    local _, center_g = safe_call(handler, "GetGlassCenter")
    local _, right_g = safe_call(handler, "GetGlassRight")

    local items = {}
    pcall(function()
        handler.GlassesOnBoard:ForEach(function(idx, elem)
            local g = elem:get()
            if is_valid(g) then
                local drink = safe_get(g, "DrinkData", nil)
                local drink_id = 0
                local drink_name = ""
                local base_alc = 0
                local final_alc = 0
                local blessed_alc = nil
                local blessing_cnt = 0

                if is_valid(drink) then
                    drink_id = safe_get(drink, "DrinkID", 0)
                    drink_name = safe_text(safe_get(drink, "DrinkName", nil))
                    if drink_name == "" then drink_name = safe_name(drink:GetFName()) end
                    base_alc = safe_get(drink, "Alcohol", 0)
                    final_alc = safe_get(drink, "FinalAlcohol", base_alc)
                    blessing_cnt = safe_get(drink, "AppliedBlessingCount", 0)
                    local ok_b, bval = safe_call(main_game, "GetBlessedAlcohol", drink)
                    if ok_b and type(bval) == "number" then blessed_alc = bval end
                end

                local mult = 1.0
                pcall(function()
                    local eff = g.EffectToDrink
                    if eff and type(eff.Multiplier) == "number" and eff.Multiplier > 0 then
                        mult = eff.Multiplier
                    end
                end)

                local disp_idx = idx - 1
                local ok_di, di = safe_call(handler, "GetDisplayIndex", g)
                if ok_di and type(di) == "number" then disp_idx = di end

                local slot_key = "num"
                local slot_label = "Glass #" .. tostring(idx)
                if is_valid(left_g) and g == left_g then
                    slot_key = "left"
                    slot_label = "Left"
                    disp_idx = 0
                elseif is_valid(center_g) and g == center_g then
                    slot_key = "center"
                    slot_label = "Center"
                    disp_idx = 1
                elseif is_valid(right_g) and g == right_g then
                    slot_key = "right"
                    slot_label = "Right"
                    disp_idx = 2
                end

                local eff_base = blessed_alc or (final_alc ~= 0 and final_alc or base_alc)
                local effective = math.floor(eff_base * mult + 0.5)
                if effective > 99 then effective = 99 end

                local sel_by_key = "none"
                local sel_by = "Unselected"
                local sel_obj = safe_get(g, "SelectedBy", nil)
                if is_valid(sel_obj) then
                    local player = safe_get(main_game, "Player", nil)
                    local fam = safe_get(main_game, "Bartender", nil)
                    if is_valid(player) and sel_obj == player then
                        sel_by_key = "player"
                        sel_by = "Player"
                    elseif is_valid(fam) and sel_obj == fam then
                        sel_by_key = "fam"
                        sel_by = "Femme"
                    else
                        sel_by_key = "other"
                        sel_by = "Selected"
                    end
                end

                items[#items + 1] = {
                    index = disp_idx,
                    slot = slot_label,
                    slot_key = slot_key,
                    slot_num = idx,
                    drink_id = drink_id,
                    name = drink_name,
                    base_alcohol = base_alc,
                    final_alcohol = eff_base,
                    multiplier = mult,
                    effective_alcohol = effective,
                    blessing_count = blessing_cnt,
                    opened = safe_get(g, "bIsOpenedToPlayer", false) == true,
                    selected_by = sel_by,
                    selected_by_key = sel_by_key,
                }
            end
        end)
    end)

    table.sort(items, function(a, b) return a.index < b.index end)
    if #items == 0 then return json.empty_array() end
    return items
end

-- ============================================================================
-- Continuous Enforcement (Lock Player Alcohol, Free Reroll, Glass Reveal)
-- ============================================================================
local function enforce_continuous_cheats(main_game, progress, soul)
    -- Feature 1: Keep glasses revealed
    enforce_reveal_glasses(main_game)

    -- Feature 2: Lock player alcohol to 0
    if State.lock_player_zero and is_valid(main_game) then
        local player = safe_get(main_game, "Player", nil)
        if is_valid(player) then
            local st = safe_get(player, "DrinkerStatus", nil)
            if is_valid(st) then
                local cur = safe_get(st, "AlcoholCurrent", 0)
                if cur ~= 0 then
                    safe_call(st, "SetCurrentAlcohol", 0, false)
                end
            end
        end
    end

    -- Feature 6: Free unlimited drink deck reroll
    if State.free_reroll then
        if is_valid(soul) then
            pcall(function()
                if soul.CachedPassiveTotals.FreeChangeCountBonus < 99 then
                    soul.CachedPassiveTotals.FreeChangeCountBonus = 99
                end
                if soul.ActiveRoundTotals.FreeChangeCountBonus < 99 then
                    soul.ActiveRoundTotals.FreeChangeCountBonus = 99
                end
            end)
        end
        if is_valid(progress) then
            local ok_gl, gl_data = safe_call(progress, "GetCurrentGameLevelData")
            if ok_gl and is_valid(gl_data) then
                pcall(function()
                    if gl_data.RerollCostBase ~= 0 then
                        gl_data.RerollCostBase = 0
                    end
                end)
            end
        end
    end
end

-- ============================================================================
-- Hooks Installation (for zero-latency glass reveal & alcohol lock)
-- ============================================================================
local function install_hooks()
    if State.hooks_installed then return end
    local ok_any = false

    pcall(function()
        RegisterHook("/Script/Bacchus.BCS_GlassPlacementHandler:Shuffle", function()
        end, function(self_ctx)
            if State.reveal_glasses then
                ExecuteInGameThread(function()
                    local mg = find_subsystem("BCS_MainGameSubsystem")
                    enforce_reveal_glasses(mg)
                end)
            end
        end)
        ok_any = true
    end)

    pcall(function()
        RegisterHook("/Script/Bacchus.BCS_Glass:CloseFromPlayer", function()
        end, function(self_ctx)
            if State.reveal_glasses then
                local glass = self_ctx:get()
                ExecuteInGameThread(function()
                    if is_valid(glass) and State.reveal_glasses then
                        reveal_single_glass(glass)
                    end
                end)
            end
        end)
        ok_any = true
    end)

    pcall(function()
        RegisterHook("/Script/Bacchus.BCS_DrinkerStatusComponent:SetCurrentAlcohol", function()
        end, function(self_ctx)
            if State.lock_player_zero then
                local st = self_ctx:get()
                ExecuteInGameThread(function()
                    local mg = find_subsystem("BCS_MainGameSubsystem")
                    if is_valid(mg) and is_valid(st) then
                        local player = safe_get(mg, "Player", nil)
                        if is_valid(player) and safe_get(player, "DrinkerStatus", nil) == st then
                            if safe_get(st, "AlcoholCurrent", 0) ~= 0 then
                                safe_call(st, "SetCurrentAlcohol", 0, false)
                            end
                        end
                    end
                end)
            end
        end)
        ok_any = true
    end)

    pcall(function()
        RegisterHook("/Script/Bacchus.BCS_UserSettingsSubsystem:SetLanguageByIndex", function()
        end, function()
            ExecuteInGameThread(function()
                State.catalog_dirty = true
                detect_game_culture()
            end)
        end)
        ok_any = true
    end)

    if ok_any then
        State.hooks_installed = true
        log("Native UE hooks installed successfully.")
    end
end

-- ============================================================================
-- Command Execution (from Overlay Panel or Hotkeys)
-- ============================================================================
local function execute_command(cmd)
    if type(cmd) ~= "table" or type(cmd.action) ~= "string" then return end
    local act = cmd.action
    local mg, progress, soul, search = get_subsystems()

    -- Feature 1
    if act == "set_reveal_glasses" then
        State.reveal_glasses = cmd.value == true
        if State.reveal_glasses then
            enforce_reveal_glasses(mg)
            set_status("status_reveal_on", nil, "Enabled: Glass Reveal")
        else
            close_unselected_glasses(mg)
            set_status("status_reveal_off", nil, "Disabled: Glass Reveal")
        end
        return
    elseif act == "reveal_glasses_now" then
        local prev = State.reveal_glasses
        State.reveal_glasses = true
        enforce_reveal_glasses(mg)
        State.reveal_glasses = prev
        set_status("status_reveal_now", nil, "Forced reveal of all glasses on table")
        return
    end

    -- Feature 2: Player & Bartender Alcohol
    if act == "set_lock_player_zero" then
        State.lock_player_zero = cmd.value == true
        if State.lock_player_zero and is_valid(mg) then
            local p = safe_get(mg, "Player", nil)
            if is_valid(p) and is_valid(safe_get(p, "DrinkerStatus", nil)) then
                safe_call(p.DrinkerStatus, "SetCurrentAlcohol", 0, true)
            end
            set_status("status_lock_zero_on", nil, "Enabled: Lock Player Alcohol = 0")
        else
            set_status("status_lock_zero_off", nil, "Disabled: Lock Player Alcohol")
        end
        return
    elseif act == "player_set_alcohol" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local p = safe_get(mg, "Player", nil)
        local st = is_valid(p) and safe_get(p, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_player_status", nil, "Player status component not found") return end
        local v = math.max(0, math.floor(tonumber(cmd.value) or 0))
        if v > 0 then State.lock_player_zero = false end
        safe_call(st, "SetCurrentAlcohol", v, true)
        set_status("status_player_set_alc", { v }, "Player alcohol set to " .. tostring(v))
        return
    elseif act == "player_add_alcohol" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local p = safe_get(mg, "Player", nil)
        local st = is_valid(p) and safe_get(p, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_player_status", nil, "Player status component not found") return end
        local delta = math.floor(tonumber(cmd.value) or 0)
        local cur = safe_get(st, "AlcoholCurrent", 0)
        local nxt = math.max(0, cur + delta)
        if nxt > 0 then State.lock_player_zero = false end
        safe_call(st, "SetCurrentAlcohol", nxt, true)
        set_status("status_player_add_alc", { nxt }, "Player alcohol adjusted to " .. tostring(nxt))
        return
    elseif act == "player_next_bust" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local p = safe_get(mg, "Player", nil)
        local st = is_valid(p) and safe_get(p, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_player_status", nil, "Player status component not found") return end
        State.lock_player_zero = false
        local amax = safe_get(st, "AlcoholMax", 10)
        local target = math.max(0, amax - 1)
        safe_call(st, "SetCurrentAlcohol", target, true)
        set_status("status_player_next_bust", { target, amax }, "Player set 1 away from bust (" .. tostring(target) .. "/" .. tostring(amax) .. ")")
        return
    elseif act == "player_instant_bust" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local p = safe_get(mg, "Player", nil)
        local st = is_valid(p) and safe_get(p, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_player_status", nil, "Player status component not found") return end
        State.lock_player_zero = false
        local amax = safe_get(st, "AlcoholMax", 10)
        safe_call(st, "SetCurrentAlcohol", amax + 5, true)
        safe_call(st, "Bust")
        set_status("status_player_instant_bust", nil, "Triggered player instant bust")
        return
    elseif act == "fam_set_alcohol" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local fam = safe_get(mg, "Bartender", nil)
        local st = is_valid(fam) and safe_get(fam, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_fam_status", nil, "Femme Soule status component not found") return end
        local v = math.max(0, math.floor(tonumber(cmd.value) or 0))
        safe_call(st, "SetCurrentAlcohol", v, true)
        set_status("status_fam_set_alc", { v }, "Femme Soule alcohol set to " .. tostring(v))
        return
    elseif act == "fam_add_alcohol" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local fam = safe_get(mg, "Bartender", nil)
        local st = is_valid(fam) and safe_get(fam, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_fam_status", nil, "Femme Soule status component not found") return end
        local delta = math.floor(tonumber(cmd.value) or 0)
        local cur = safe_get(st, "AlcoholCurrent", 0)
        local nxt = math.max(0, cur + delta)
        safe_call(st, "SetCurrentAlcohol", nxt, true)
        set_status("status_fam_add_alc", { nxt }, "Femme Soule alcohol adjusted to " .. tostring(nxt))
        return
    elseif act == "fam_one_away" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local fam = safe_get(mg, "Bartender", nil)
        local st = is_valid(fam) and safe_get(fam, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_fam_status", nil, "Femme Soule status component not found") return end
        local amax = safe_get(st, "AlcoholMax", 10)
        local target = math.max(0, amax - 1)
        safe_call(st, "SetCurrentAlcohol", target, true)
        set_status("status_fam_one_away", { target, amax }, "Femme Soule set 1 away from bust (" .. tostring(target) .. "/" .. tostring(amax) .. ")")
        return
    elseif act == "fam_overkill" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local fam = safe_get(mg, "Bartender", nil)
        local st = is_valid(fam) and safe_get(fam, "DrinkerStatus", nil) or nil
        if not is_valid(st) then set_status("status_no_fam_status", nil, "Femme Soule status component not found") return end
        local amax = safe_get(st, "AlcoholMax", 10)
        local rule = safe_get(mg, "MainGameRule", nil)
        local margin = is_valid(rule) and safe_get(rule, "OverkillAlcoholMargin", 10) or 10
        local target = amax + margin + 2
        safe_call(st, "SetCurrentAlcohol", target, true)
        set_status("status_fam_overkill", { target, amax }, "Femme Soule set to Overkill (" .. tostring(target) .. "/" .. tostring(amax) .. ")")
        return
    end

    -- Feature 3: Meta Progression
    if act == "set_player_level" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local v = math.max(1, math.floor(tonumber(cmd.value) or 1))
        safe_call(progress, "SetPlayerLevel", v)
        safe_call(progress, "RefreshEffectiveAlcoholMax")
        set_status("status_set_level", { v }, "Player level set to Lv." .. tostring(v))
        return
    elseif act == "max_player_level" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local ok_m, max_lvl = safe_call(progress, "GetMaxPlayerLevel")
        local target = (ok_m and type(max_lvl) == "number" and max_lvl > 0) and max_lvl or 20
        safe_call(progress, "SetPlayerLevel", target)
        safe_call(progress, "ResetLP")
        safe_call(progress, "RefreshEffectiveAlcoholMax")
        set_status("status_max_level", { target }, "Maxed player level Lv." .. tostring(target) .. " and refilled LP")
        return
    elseif act == "set_coins" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local v = math.max(0, math.floor(tonumber(cmd.value) or 0))
        safe_call(progress, "SetCoin", v)
        set_status("status_set_coins", { v }, "Coins set to " .. tostring(v))
        return
    elseif act == "add_coins" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local d = math.floor(tonumber(cmd.value) or 1000)
        safe_call(progress, "AddCoin", d)
        set_status("status_add_coins", { d }, "Added coins +" .. tostring(d))
        return
    elseif act == "set_lp" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local v = math.max(0, math.floor(tonumber(cmd.value) or 0))
        safe_call(progress, "SetLP", v)
        set_status("status_set_lp", { v }, "Candle LP set to " .. tostring(v))
        return
    elseif act == "reset_lp" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        safe_call(progress, "ResetLP")
        set_status("status_reset_lp", nil, "Candle LP refilled")
        return
    elseif act == "set_alcohol_max" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local v = math.max(1, math.floor(tonumber(cmd.value) or 20))
        safe_call(progress, "SetAlcoholMax", v)
        if is_valid(mg) then
            local p = safe_get(mg, "Player", nil)
            if is_valid(p) and is_valid(safe_get(p, "DrinkerStatus", nil)) then
                safe_call(p.DrinkerStatus, "SetAlcoholMax", v)
            end
        end
        set_status("status_set_alc_max", { v }, "Max alcohol tolerance set to " .. tostring(v))
        return
    elseif act == "save_game" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        safe_call(progress, "AsyncSaveData")
        set_status("status_save_game", nil, "Triggered game save (AsyncSaveData)")
        return
    end

    -- Feature 4: 99-Duel Challenge & Round Jump
    if act == "unlock_challenge" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local rule = safe_get(progress, "MainGameRule", nil)
        local eid = is_valid(rule) and safe_get(rule, "ChallengeUnlockEndingID", 10) or 10
        safe_call(progress, "AchieveEnding", eid)
        safe_call(progress, "AsyncSaveData")
        set_status("status_unlock_challenge", { eid }, "Unlocked 99-Duel Challenge Mode (Ending #" .. tostring(eid) .. ")")
        return
    elseif act == "jump_challenge_round" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local ok_ch, in_ch = safe_call(progress, "IsInChallengeMode")
        if not (ok_ch and in_ch) then
            set_status("status_not_in_challenge", nil, "Please enter 99-Duel Challenge Mode first")
            return
        end

        local target = math.max(1, math.min(99, math.floor(tonumber(cmd.value) or 98)))
        local target_wins = target - 1

        -- In Challenge Mode (GameLevel == MaxGameLevel), the true round counter is
        -- CurrentLevelWinCount + 1 (used by GetCurrentRoundNumber, GetCurrentLevelRoundIndex,
        -- GetChallengeContinueLabel, TryAdvanceChallengeRounds, and IsFinalLevelCleared).
        safe_call(progress, "SetCurrentLevelWinCount", target_wins)

        -- Repair guard: AdvanceClearedRoundIndex() requires ClearedRound < CurrentRound on win.
        -- If an earlier run set CurrentRound == ClearedRound mid-battle, restore CurrentRound > ClearedRound
        -- without disturbing normal Search-mode state (where CurrentRound == ClearedRound until next battle).
        local cur_r = safe_get(progress, "CurrentRound", 0)
        local clr_r = safe_get(progress, "ClearedRound", 0)
        local in_battle_now = false
        if is_valid(mg) and is_valid(safe_get(mg, "Player", nil)) then
            local sd_now = safe_get(progress, "SaveData", nil)
            local in_search_now = false
            if is_valid(sd_now) then
                pcall(function() in_search_now = sd_now.SearchState.bInProgress == true end)
            end
            if not in_search_now then
                in_battle_now = true
            end
        end
        if in_battle_now and clr_r >= cur_r then
            safe_call(progress, "SetCurrentRoundIndex", clr_r + 1)
        end

        safe_call(progress, "AsyncSaveData")
        set_status("status_jump_challenge", { target }, "Challenge round jumped to #" .. tostring(target))
        return
    elseif act == "set_game_level" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local lvl = math.max(1, math.min(5, math.floor(tonumber(cmd.value) or 1)))
        safe_call(progress, "SetCurrentGameLevel", lvl)
        set_status("status_set_game_level", { lvl }, "GameLevel set to " .. tostring(lvl))
        return
    elseif act == "set_level_win_count" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local cnt = math.max(0, math.floor(tonumber(cmd.value) or 0))
        safe_call(progress, "SetCurrentLevelWinCount", cnt)
        set_status("status_set_win_count", { cnt }, "Level win count set to " .. tostring(cnt))
        return
    end

    -- Feature 6: Drink Deck & Trick Cards
    if act == "set_free_reroll" then
        State.free_reroll = cmd.value == true
        if State.free_reroll then
            enforce_continuous_cheats(mg, progress, soul)
            set_status("status_free_reroll_on", nil, "Enabled: Free Unlimited Drink Reroll")
        else
            if is_valid(soul) then
                pcall(function()
                    soul.CachedPassiveTotals.FreeChangeCountBonus = 0
                    soul.ActiveRoundTotals.FreeChangeCountBonus = 0
                end)
            end
            set_status("status_free_reroll_off", nil, "Disabled: Free Unlimited Drink Reroll")
        end
        return
    elseif act == "unlock_all_drinks" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        refresh_catalogs(mg, progress, soul)
        local cnt = 0
        for _, d in ipairs(State.cached_drinks) do
            local asset = find_drink_asset_by_id(progress, d.id)
            if is_valid(asset) then
                safe_call(progress, "UnlockDrink", asset)
                if is_valid(mg) then safe_call(mg, "AddDrinkToDeckOption", asset) end
                cnt = cnt + 1
            end
        end
        State.catalog_dirty = true
        set_status("status_unlock_all_drinks", { cnt }, "Unlocked all " .. tostring(cnt) .. " drinks")
        return
    elseif act == "add_drink_to_deck" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        local did = math.floor(tonumber(cmd.value) or 0)
        local asset = find_drink_asset_by_id(progress, did)
        if not is_valid(asset) then set_status("status_drink_not_found", { did }, "Drink not found ID=" .. tostring(did)) return end
        safe_call(mg, "AddDrinkToDeckRandom", asset, true)
        local dname = safe_text(safe_get(asset, "DrinkName", nil))
        if dname == "" then dname = tostring(did) end
        set_status("status_add_drink_deck", { dname }, "Shuffled drink into deck: " .. dname)
        return
    elseif act == "give_trick_card" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local sid = math.floor(tonumber(cmd.value) or 0)
        local asset = find_skill_asset_by_id(progress, sid)
        if not is_valid(asset) then set_status("status_skill_not_found", { sid }, "Trick card not found ID=" .. tostring(sid)) return end
        safe_call(progress, "AddCurrentSkillItemAllowOverLimit", asset)
        sync_hand_cards_ui(mg, progress)
        local sname = safe_text(safe_get(asset, "ItemName", nil))
        if sname == "" then sname = tostring(sid) end
        set_status("status_give_trick", { sname }, "Added trick card to hand: " .. sname)
        return
    elseif act == "set_trick_rank" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local sid = math.floor(tonumber(cmd.skill_id) or 0)
        local rk = math.max(0, math.min(3, math.floor(tonumber(cmd.rank) or 3)))
        safe_call(progress, "SetSkillRank", sid, rk)
        State.catalog_dirty = true
        local lv_str = (rk >= 3 and "MAX" or tostring(rk + 1))
        set_status("status_set_trick_rank", { sid, lv_str }, "Upgraded trick card #" .. tostring(sid) .. " to Lv." .. lv_str)
        return
    elseif act == "max_all_trick_ranks" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        refresh_catalogs(mg, progress, soul)
        local cnt = 0
        for _, sk in ipairs(State.cached_skills) do
            if sk.id >= 1 and sk.id <= 10 then
                safe_call(progress, "SetSkillRank", sk.id, 3)
                cnt = cnt + 1
            end
        end
        State.catalog_dirty = true
        set_status("status_max_all_tricks", { cnt }, "Maxed all " .. tostring(cnt) .. " trick cards to Lv.MAX")
        return
    elseif act == "clear_seals" then
        if not is_valid(mg) then set_status("status_not_in_battle", nil, "Not in battle") return end
        safe_call(mg, "ClearAllSkillItemSeals")
        safe_call(mg, "ClearAllSkillItemFaceDown")
        set_status("status_clear_seals", nil, "Cleared all trick card seals & face-down states")
        return
    elseif act == "clear_trick_hand" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        safe_call(progress, "ClearCurrentSkillItems")
        sync_hand_cards_ui(mg, progress)
        set_status("status_clear_hand", nil, "Cleared current trick card hand")
        return
    elseif act == "refresh_catalogs" then
        refresh_catalogs(mg, progress, soul)
        set_status("status_refresh_catalogs", nil, "Rescanned drinks & trick cards catalog")
        return
    end

    -- Feature 9: Story Flags & Key Items Tweaks
    if act == "set_one_night_count" then
        if not is_valid(progress) then set_status("status_no_progress", nil, "Progress subsystem not found") return end
        local sd = safe_get(progress, "SaveData", nil)
        if not is_valid(sd) then set_status("status_no_save", nil, "No active save loaded") return end
        local n = math.max(0, math.floor(tonumber(cmd.value) or 0))
        pcall(function() sd.OneNightCount = n end)
        set_status("status_set_one_night", { n }, "Set OneNightCount = " .. tostring(n))
        return
    elseif act == "grant_key_item" then
        if not is_valid(soul) then set_status("status_no_soul_sys", nil, "Soul subsystem not found") return end
        local kid = tostring(cmd.value or "")
        if kid == "" then return end
        safe_call(soul, "GrantKeyItem", FName(kid))
        if is_valid(search) then safe_call(search, "RefreshKeyItemDisplays") end
        local klabel = kid
        for _, k in ipairs(State.cached_key_items) do
            if k.id == kid and k.name ~= "" then klabel = k.name break end
        end
        set_status("status_grant_key", { klabel }, "Granted key item: " .. klabel)
        return
    elseif act == "remove_key_item" then
        if not is_valid(soul) then set_status("status_no_soul_sys", nil, "Soul subsystem not found") return end
        local kid = tostring(cmd.value or "")
        if kid == "" then return end
        safe_call(soul, "RemoveKeyItem", FName(kid))
        if is_valid(search) then safe_call(search, "RefreshKeyItemDisplays") end
        local klabel = kid
        for _, k in ipairs(State.cached_key_items) do
            if k.id == kid and k.name ~= "" then klabel = k.name break end
        end
        set_status("status_remove_key", { klabel }, "Removed key item: " .. klabel)
        return
    elseif act == "refresh_search_souls" then
        if not is_valid(search) then set_status("status_not_in_search", nil, "Not in search mode") return end
        if is_valid(soul) then
            local is_win = safe_get(search, "bIsWon", true) == true
            safe_call(soul, "BuildSearchAssignments", is_win)
        end
        safe_call(search, "RefreshSoulInteractPoints")
        set_status("status_refresh_souls", nil, "Refreshed exploration souls in current area")
        return
    end
end

-- ============================================================================
-- State Snapshot Builder (Lua -> Panel IPC)
-- ============================================================================
local function build_state_snapshot()
    local mg, progress, soul, search = get_subsystems()
    local game_culture = detect_game_culture()

    if State.catalog_dirty or #State.cached_drinks == 0 or #State.cached_skills == 0 then
        refresh_catalogs(mg, progress, soul)
    end

    local in_battle = false
    local p_alc, p_max, p_busted = 0, 0, false
    local f_alc, f_max, f_busted = 0, 0, false
    local current_turn, current_phase = 0, 0
    local fam_overkill, trick_overuse = false, false
    local overkill_margin = 10

    if is_valid(mg) then
        local p = safe_get(mg, "Player", nil)
        local f = safe_get(mg, "Bartender", nil)
        if is_valid(p) then
            local st = safe_get(p, "DrinkerStatus", nil)
            if is_valid(st) then
                in_battle = true
                p_alc = safe_get(st, "AlcoholCurrent", 0)
                p_max = safe_get(st, "AlcoholMax", 0)
                p_busted = safe_get(st, "bBusted", false) == true
            end
        end
        if is_valid(f) then
            local st = safe_get(f, "DrinkerStatus", nil)
            if is_valid(st) then
                f_alc = safe_get(st, "AlcoholCurrent", 0)
                f_max = safe_get(st, "AlcoholMax", 0)
                f_busted = safe_get(st, "bBusted", false) == true
            end
        end
        current_turn = safe_get(mg, "CurrentTurn", 0)
        current_phase = safe_get(mg, "CurrentPhase", 0)
        local ok_ok, v_ok = safe_call(mg, "IsFamOverkill")
        if ok_ok then fam_overkill = v_ok == true end
        local ok_to, v_to = safe_call(mg, "IsTrickOveruseSelfDestructPending", mg)
        if ok_to then trick_overuse = v_to == true end
        local rule = safe_get(mg, "MainGameRule", nil)
        if is_valid(rule) then
            overkill_margin = safe_get(rule, "OverkillAlcoholMargin", 10)
        end
    end

    -- Progression & Save Data
    local prog = {
        valid = is_valid(progress),
        player_level = 1,
        max_player_level = 20,
        total_xp = 0,
        coins = 0,
        lp = 0,
        max_lp = 3,
        alcohol_max = 0,
        game_level = 1,
        current_round = 0,
        cleared_round = 0,
        level_win_count = 0,
        in_challenge = false,
        challenge_unlocked = false,
        challenge_battle_round = 0,
        hand_cards = json.empty_array(),
    }

    local story = {
        has_save = false,
        one_night_count = 0,
        one_night_target = 3,
        fam_in_room = false,
        fam_morning_talk = false,
        fam_docs_read = false,
        bar_drink_used = false,
        rabbit_memo = false,
        has_won_fam = false,
        trick_overuse_pending = trick_overuse,
        fam_overkill = fam_overkill,
        seen_paintings = json.empty_array(),
        achieved_endings = json.empty_array(),
        run_endings = json.empty_array(),
        owned_keys = json.empty_array(),
        ever_keys = json.empty_array(),
        acquired_souls = json.empty_array(),
        in_search = false,
    }

    if is_valid(progress) then
        prog.player_level = safe_get(progress, "CurrentPlayerLevel", 1)
        local ok_ml, ml = safe_call(progress, "GetMaxPlayerLevel")
        if ok_ml and type(ml) == "number" and ml > 0 then prog.max_player_level = ml end
        prog.total_xp = safe_get(progress, "CurrentTotalXP", 0)
        prog.coins = safe_get(progress, "CurrentCoins", 0)
        prog.lp = safe_get(progress, "CurrentLP", 0)
        prog.max_lp = safe_get(progress, "CurrentMaxLP", 3)
        prog.alcohol_max = safe_get(progress, "CurrentAlcoholMax", 0)
        prog.game_level = safe_get(progress, "CurrentGameLevel", 1)
        prog.current_round = safe_get(progress, "CurrentRound", 0)
        prog.cleared_round = safe_get(progress, "ClearedRound", 0)
        prog.level_win_count = safe_get(progress, "CurrentLevelWinCount", 0)

        local ok_ic, ic = safe_call(progress, "IsInChallengeMode")
        if ok_ic then prog.in_challenge = ic == true end
        local ok_cu, cu = safe_call(progress, "IsChallengeUnlocked")
        if ok_cu then prog.challenge_unlocked = cu == true end

        if prog.in_challenge then
            local ok_lr, lr = safe_call(progress, "GetCurrentLevelRoundIndex")
            local cur_ch_round = (ok_lr and type(lr) == "number" and lr > 0) and lr or (prog.level_win_count + 1)
            prog.challenge_battle_round = math.max(1, math.min(99, cur_ch_round))
        end

        -- Current Trick Cards in hand
        local hand = {}
        pcall(function()
            progress.CurrentSkillItems:ForEach(function(_, elem)
                local sk = elem:get()
                if is_valid(sk) then
                    local sid = safe_get(sk, "SkillItemID", 0)
                    local sname = safe_text(safe_get(sk, "ItemName", nil))
                    if sname == "" then sname = safe_name(sk:GetFName()) end
                    hand[#hand + 1] = {
                        id = sid,
                        name = sname,
                        sealed = safe_get(sk, "bIsSealed", false) == true,
                        facedown = safe_get(sk, "bIsFaceDown", false) == true,
                    }
                end
            end)
        end)
        if #hand > 0 then prog.hand_cards = hand end

        local rule = safe_get(progress, "MainGameRule", nil)
        if is_valid(rule) then
            story.one_night_target = safe_get(rule, "OneNightEndingCount", 3)
        end

        local sd = safe_get(progress, "SaveData", nil)
        if is_valid(sd) then
            story.has_save = true
            story.one_night_count = safe_get(sd, "OneNightCount", 0)
            story.fam_in_room = safe_get(sd, "bFamInRoom", false) == true
            story.fam_morning_talk = safe_get(sd, "bFamRoomMorningTalkPending", false) == true
            story.rabbit_memo = safe_get(sd, "bHasAcquiredRabbitMemo", false) == true
            story.has_won_fam = safe_get(sd, "bHasWonAgainstFam", false) == true
            pcall(function()
                story.fam_docs_read = sd.SearchState.bFamRoomDocumentsRead == true
                story.bar_drink_used = sd.SearchState.bBarDrinkUsed == true
                if sd.SearchState.bInProgress == true then
                    story.in_search = true
                end
            end)

            local paintings = {}
            pcall(function()
                sd.SeenPaintingIDs:ForEach(function(_, elem)
                    local pn = safe_name(elem:get())
                    if pn ~= "" then paintings[#paintings + 1] = pn end
                end)
            end)
            if #paintings > 0 then story.seen_paintings = paintings end

            local endings = {}
            pcall(function()
                sd.AchievedEndingIDs:ForEach(function(_, elem)
                    endings[#endings + 1] = elem:get()
                end)
            end)
            if #endings > 0 then story.achieved_endings = endings end

            local run_ed = {}
            pcall(function()
                sd.EndingIDsReachedThisRun:ForEach(function(_, elem)
                    run_ed[#run_ed + 1] = elem:get()
                end)
            end)
            if #run_ed > 0 then story.run_endings = run_ed end
        end
    end

    if is_valid(soul) then
        local owned = {}
        pcall(function()
            soul.OwnedKeyItemIDs:ForEach(function(_, elem)
                local kn = safe_name(elem:get())
                if kn ~= "" then owned[#owned + 1] = kn end
            end)
        end)
        if #owned > 0 then story.owned_keys = owned end

        local ever = {}
        pcall(function()
            soul.EverAcquiredKeyItemIDs:ForEach(function(_, elem)
                local kn = safe_name(elem:get())
                if kn ~= "" then ever[#ever + 1] = kn end
            end)
        end)
        if #ever > 0 then story.ever_keys = ever end

        local souls_arr = {}
        pcall(function()
            soul.AcquiredSoulCounts:ForEach(function(k, v)
                local sid = safe_name(k:get())
                local cnt = v:get()
                if sid ~= "" and type(cnt) == "number" and cnt > 0 then
                    local sname = sid
                    local ok_fs, sasset = safe_call(soul, "FindSoulByID", k:get())
                    if ok_fs and is_valid(sasset) then
                        local n = safe_text(safe_get(sasset, "SoulName", nil))
                        if n ~= "" then sname = n end
                    end
                    souls_arr[#souls_arr + 1] = { id = sid, name = sname, count = cnt }
                end
            end)
        end)
        table.sort(souls_arr, function(a, b) return a.id < b.id end)
        if #souls_arr > 0 then story.acquired_souls = souls_arr end
    end

    local glasses_info = collect_glasses_info(mg)
    -- If player is actively in Search/Free-Roam mode (and no battle glasses on board), mark battle inactive for UI clarity
    if story.in_search and #glasses_info == 0 then
        in_battle = false
    end

    return {
        ts = os.time(),
        game_culture = game_culture,
        last_msg = State.last_msg,
        last_status = {
            key = State.last_status_key,
            args = #State.last_status_args > 0 and State.last_status_args or json.empty_array(),
        },
        last_cmd_seq = State.last_cmd_seq,
        toggles = {
            reveal_glasses = State.reveal_glasses,
            lock_player_zero = State.lock_player_zero,
            free_reroll = State.free_reroll,
        },
        battle = {
            active = in_battle,
            turn = current_turn,
            phase = current_phase,
            overkill_margin = overkill_margin,
            player_alcohol = p_alc,
            player_max = p_max,
            player_busted = p_busted,
            fam_alcohol = f_alc,
            fam_max = f_max,
            fam_busted = f_busted,
            glasses = glasses_info,
        },
        progress = prog,
        story = story,
        catalog = {
            drinks = #State.cached_drinks > 0 and State.cached_drinks or json.empty_array(),
            skills = #State.cached_skills > 0 and State.cached_skills or json.empty_array(),
            key_items = #State.cached_key_items > 0 and State.cached_key_items or json.empty_array(),
        },
    }
end

local function write_state_file(snap)
    local encoded = json.encode(snap)
    local f = io.open(STATE_TMP, "wb")
    if not f then return end
    f:write(encoded)
    f:close()
    os.remove(STATE_FILE)
    os.rename(STATE_TMP, STATE_FILE)
end

local function poll_and_run_commands()
    local f = io.open(CMD_FILE, "rb")
    if not f then return end
    local raw = f:read("*a")
    f:close()
    os.remove(CMD_FILE)

    local payload = json.decode(raw)
    if not payload then return end
    if payload.seq and payload.seq <= State.last_cmd_seq then return end
    if payload.seq then State.last_cmd_seq = payload.seq end

    if type(payload.commands) == "table" then
        for _, c in ipairs(payload.commands) do
            pcall(execute_command, c)
        end
    elseif type(payload.action) == "string" then
        pcall(execute_command, payload)
    end
end

-- ============================================================================
-- In-Game Hotkeys (Work even when Panel is hidden!)
-- ============================================================================
local function register_hotkeys()
    -- F2: Toggle 3D Glass Reveal
    RegisterKeyBind(Key.F2, function()
        ExecuteInGameThread(function()
            execute_command({ action = "set_reveal_glasses", value = not State.reveal_glasses })
        end)
    end)

    -- F3: Toggle Lock Player Alcohol = 0
    RegisterKeyBind(Key.F3, function()
        ExecuteInGameThread(function()
            execute_command({ action = "set_lock_player_zero", value = not State.lock_player_zero })
        end)
    end)

    -- F4: Set Fam to Overkill line (max + 12)
    RegisterKeyBind(Key.F4, function()
        ExecuteInGameThread(function()
            execute_command({ action = "fam_overkill" })
        end)
    end)

    -- F5: Set Player 1 away from bust (quick lose to Toilet)
    RegisterKeyBind(Key.F5, function()
        ExecuteInGameThread(function()
            execute_command({ action = "player_next_bust" })
        end)
    end)

    -- F6: Toggle Free Unlimited Reroll
    RegisterKeyBind(Key.F6, function()
        ExecuteInGameThread(function()
            execute_command({ action = "set_free_reroll", value = not State.free_reroll })
        end)
    end)

    log("In-game hotkeys registered: F2=透视, F3=锁0醉酒, F4=女神超醉, F5=玩家差1度吐, F6=免费改酒单 (F1/Insert=面板显隐)")
end

-- ============================================================================
-- Auto-launch Native Overlay Panel (if present)
-- ============================================================================
local function launch_overlay_panel()
    if State.panel_launched then return end
    local f = io.open(PANEL_EXE, "rb")
    if not f then
        log("Overlay panel exe not found at: " .. PANEL_EXE)
        return
    end
    f:close()
    State.panel_launched = true
    local win_exe = PANEL_EXE:gsub("/", "\\")
    local win_ipc = IPC_DIR:gsub("/", "\\")
    -- Launch silently via start "" so it does not block the game thread
    local cmd = string.format('start "" "%s" --ipc "%s" --watch "PUKEY_GODDESS_SHOT_TRICK-Win64-Shipping"', win_exe, win_ipc)
    pcall(function() os.execute(cmd) end)
    log("Launched overlay panel: " .. win_exe)
end

-- ============================================================================
-- Main Startup & Periodic Loop
-- ============================================================================
log("DrunkenGoddessHelper v1.0 loaded! Mod dir = " .. MOD_DIR)
register_hotkeys()

ExecuteWithDelay(2000, function()
    ExecuteInGameThread(function()
        install_hooks()
        local snap = build_state_snapshot()
        write_state_file(snap)
    end)
    launch_overlay_panel()
end)

-- Fast 150ms polling loop for smooth IPC & continuous cheat enforcement
LoopAsync(150, function()
    ExecuteInGameThread(function()
        if not State.hooks_installed then
            pcall(install_hooks)
        end
        pcall(poll_and_run_commands)
        local mg, progress, soul, _ = get_subsystems()
        pcall(enforce_continuous_cheats, mg, progress, soul)
        local ok_s, snap = pcall(build_state_snapshot)
        if ok_s and snap then
            pcall(write_state_file, snap)
        end
    end)
    return false
end)
