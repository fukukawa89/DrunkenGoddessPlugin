using System.Text.Json.Serialization;

namespace DrunkenGoddessPanel;

public class StateSnapshot
{
    [JsonPropertyName("ts")] public long Ts { get; set; }
    [JsonPropertyName("game_culture")] public string GameCulture { get; set; } = "";
    [JsonPropertyName("last_msg")] public string LastMsg { get; set; } = "";
    [JsonPropertyName("last_status")] public StatusMessagePayload? LastStatus { get; set; }
    [JsonPropertyName("last_cmd_seq")] public int LastCmdSeq { get; set; }
    [JsonPropertyName("toggles")] public ToggleState Toggles { get; set; } = new();
    [JsonPropertyName("battle")] public BattleState Battle { get; set; } = new();
    [JsonPropertyName("progress")] public ProgressState Progress { get; set; } = new();
    [JsonPropertyName("story")] public StoryState Story { get; set; } = new();
    [JsonPropertyName("catalog")] public CatalogState Catalog { get; set; } = new();
}

public class StatusMessagePayload
{
    [JsonPropertyName("key")] public string Key { get; set; } = "";
    [JsonPropertyName("args")] public List<string> Args { get; set; } = new();
}

public class ToggleState
{
    [JsonPropertyName("reveal_glasses")] public bool RevealGlasses { get; set; }
    [JsonPropertyName("lock_player_zero")] public bool LockPlayerZero { get; set; }
    [JsonPropertyName("free_reroll")] public bool FreeReroll { get; set; }
}

public class BattleState
{
    [JsonPropertyName("active")] public bool Active { get; set; }
    [JsonPropertyName("turn")] public int Turn { get; set; }
    [JsonPropertyName("phase")] public int Phase { get; set; }
    [JsonPropertyName("overkill_margin")] public int OverkillMargin { get; set; } = 10;
    [JsonPropertyName("player_alcohol")] public int PlayerAlcohol { get; set; }
    [JsonPropertyName("player_max")] public int PlayerMax { get; set; }
    [JsonPropertyName("player_busted")] public bool PlayerBusted { get; set; }
    [JsonPropertyName("fam_alcohol")] public int FamAlcohol { get; set; }
    [JsonPropertyName("fam_max")] public int FamMax { get; set; }
    [JsonPropertyName("fam_busted")] public bool FamBusted { get; set; }
    [JsonPropertyName("glasses")] public List<GlassInfo> Glasses { get; set; } = new();
}

public class GlassInfo
{
    [JsonPropertyName("index")] public int Index { get; set; }
    [JsonPropertyName("slot")] public string Slot { get; set; } = "";
    [JsonPropertyName("slot_key")] public string SlotKey { get; set; } = "";
    [JsonPropertyName("slot_num")] public int SlotNum { get; set; }
    [JsonPropertyName("drink_id")] public int DrinkId { get; set; }
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    [JsonPropertyName("base_alcohol")] public int BaseAlcohol { get; set; }
    [JsonPropertyName("final_alcohol")] public int FinalAlcohol { get; set; }
    [JsonPropertyName("multiplier")] public double Multiplier { get; set; } = 1.0;
    [JsonPropertyName("effective_alcohol")] public int EffectiveAlcohol { get; set; }
    [JsonPropertyName("blessing_count")] public int BlessingCount { get; set; }
    [JsonPropertyName("opened")] public bool Opened { get; set; }
    [JsonPropertyName("selected_by")] public string SelectedBy { get; set; } = "";
    [JsonPropertyName("selected_by_key")] public string SelectedByKey { get; set; } = "";
}

public class ProgressState
{
    [JsonPropertyName("valid")] public bool Valid { get; set; }
    [JsonPropertyName("player_level")] public int PlayerLevel { get; set; }
    [JsonPropertyName("max_player_level")] public int MaxPlayerLevel { get; set; } = 20;
    [JsonPropertyName("total_xp")] public int TotalXp { get; set; }
    [JsonPropertyName("coins")] public int Coins { get; set; }
    [JsonPropertyName("lp")] public int Lp { get; set; }
    [JsonPropertyName("max_lp")] public int MaxLp { get; set; } = 3;
    [JsonPropertyName("alcohol_max")] public int AlcoholMax { get; set; }
    [JsonPropertyName("game_level")] public int GameLevel { get; set; }
    [JsonPropertyName("current_round")] public int CurrentRound { get; set; }
    [JsonPropertyName("cleared_round")] public int ClearedRound { get; set; }
    [JsonPropertyName("level_win_count")] public int LevelWinCount { get; set; }
    [JsonPropertyName("in_challenge")] public bool InChallenge { get; set; }
    [JsonPropertyName("challenge_unlocked")] public bool ChallengeUnlocked { get; set; }
    [JsonPropertyName("challenge_battle_round")] public int ChallengeBattleRound { get; set; }
    [JsonPropertyName("hand_cards")] public List<HandCardInfo> HandCards { get; set; } = new();
}

public class HandCardInfo
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    [JsonPropertyName("sealed")] public bool Sealed { get; set; }
    [JsonPropertyName("facedown")] public bool FaceDown { get; set; }
}

public class StoryState
{
    [JsonPropertyName("has_save")] public bool HasSave { get; set; }
    [JsonPropertyName("one_night_count")] public int OneNightCount { get; set; }
    [JsonPropertyName("one_night_target")] public int OneNightTarget { get; set; } = 3;
    [JsonPropertyName("fam_in_room")] public bool FamInRoom { get; set; }
    [JsonPropertyName("fam_morning_talk")] public bool FamMorningTalk { get; set; }
    [JsonPropertyName("fam_docs_read")] public bool FamDocsRead { get; set; }
    [JsonPropertyName("bar_drink_used")] public bool BarDrinkUsed { get; set; }
    [JsonPropertyName("rabbit_memo")] public bool RabbitMemo { get; set; }
    [JsonPropertyName("has_won_fam")] public bool HasWonFam { get; set; }
    [JsonPropertyName("trick_overuse_pending")] public bool TrickOverusePending { get; set; }
    [JsonPropertyName("fam_overkill")] public bool FamOverkill { get; set; }
    [JsonPropertyName("in_search")] public bool InSearch { get; set; }
    [JsonPropertyName("seen_paintings")] public List<string> SeenPaintings { get; set; } = new();
    [JsonPropertyName("achieved_endings")] public List<int> AchievedEndings { get; set; } = new();
    [JsonPropertyName("run_endings")] public List<int> RunEndings { get; set; } = new();
    [JsonPropertyName("owned_keys")] public List<string> OwnedKeys { get; set; } = new();
    [JsonPropertyName("ever_keys")] public List<string> EverKeys { get; set; } = new();
    [JsonPropertyName("acquired_souls")] public List<SoulCountInfo> AcquiredSouls { get; set; } = new();
}

public class SoulCountInfo
{
    [JsonPropertyName("id")] public string Id { get; set; } = "";
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    [JsonPropertyName("count")] public int Count { get; set; }
}

public class CatalogState
{
    [JsonPropertyName("drinks")] public List<DrinkCatalogItem> Drinks { get; set; } = new();
    [JsonPropertyName("skills")] public List<SkillCatalogItem> Skills { get; set; } = new();
    [JsonPropertyName("key_items")] public List<KeyCatalogItem> KeyItems { get; set; } = new();
}

public class DrinkCatalogItem
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    [JsonPropertyName("alcohol")] public int Alcohol { get; set; }
    [JsonPropertyName("is_special")] public bool IsSpecial { get; set; }
    [JsonPropertyName("unlocked")] public bool Unlocked { get; set; }
    [JsonPropertyName("obj_name")] public string ObjName { get; set; } = "";

    public override string ToString()
    {
        var loc = LocalizationManager.Instance;
        string special = IsSpecial ? loc.Get("catalog_tag_special_drink") : "";
        string locked = Unlocked ? "" : loc.Get("catalog_tag_locked");
        return loc.Format("catalog_drink_fmt", Id, Name, Alcohol, special, locked);
    }
}

public class SkillCatalogItem
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    [JsonPropertyName("is_special")] public bool IsSpecial { get; set; }
    [JsonPropertyName("req_alcohol")] public int ReqAlcohol { get; set; }
    [JsonPropertyName("rank")] public int Rank { get; set; }
    [JsonPropertyName("obj_name")] public string ObjName { get; set; } = "";

    public override string ToString()
    {
        if (Id >= 100) return $"[{Id}] {Name}";
        var loc = LocalizationManager.Instance;
        string lv = Rank >= 3 ? "Lv.MAX" : $"Lv.{Rank + 1}";
        string special = IsSpecial ? loc.Get("catalog_tag_special_skill") : "";
        return loc.Format("catalog_skill_fmt", Id, Name, lv, special);
    }
}

public class KeyCatalogItem
{
    [JsonPropertyName("id")] public string Id { get; set; } = "";
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    public override string ToString() => $"{Name} ({Id})";
}
