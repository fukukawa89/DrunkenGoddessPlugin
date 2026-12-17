using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace DrunkenGoddessPanel;

public class EndingRowVm
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public string Hint { get; set; } = "";
    public string StatusBadge { get; set; } = "";
    public Brush StatusColor { get; set; } = Brushes.Gray;
    public Brush BadgeBackground { get; set; } = Brushes.Transparent;
    public Brush BadgeBorder { get; set; } = Brushes.Transparent;
    public Brush RowBackground { get; set; } = Brushes.Transparent;
    public Brush RowBorder { get; set; } = Brushes.Transparent;
    public Brush TitleColor { get; set; } = Brushes.White;
    public Brush HintColor { get; set; } = Brushes.Gray;
}

public partial class MainWindow : Window
{
    private const int WM_HOTKEY = 0x0312;
    private const int HOTKEY_ID_F1 = 0x9001;
    private const int HOTKEY_ID_INS = 0x9002;
    private const uint VK_F1 = 0x70;
    private const uint VK_INSERT = 0x2D;

    private const double ExpandedWidth = 520;
    private const double ExpandedHeight = 706;
    private const double CollapsedWidth = 232;
    private const double CollapsedHeight = 44;

    [DllImport("user32.dll")]
    private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll")]
    private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    private readonly string _ipcDir;
    private readonly string _stateFile;
    private readonly string _cmdFile;
    private readonly string? _watchProcessName;

    private readonly DispatcherTimer _pollTimer;
    private readonly DispatcherTimer _watchTimer;
    private int _cmdSeq = 0;
    private bool _suppressUiEvents = false;
    private bool _hasReceivedState = false;
    private StateSnapshot _lastState = new();
    private string _catalogSignature = "";
    private bool _isCollapsed = false;

    private static readonly int[] KnownEndingIds = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };

    private static LocalizationManager Loc => LocalizationManager.Instance;

    public MainWindow(string ipcDir, string? watchProcessName)
    {
        InitializeComponent();
        _ipcDir = ipcDir;
        _stateFile = Path.Combine(ipcDir, "state.json");
        _cmdFile = Path.Combine(ipcDir, "cmd.json");
        _watchProcessName = watchProcessName;

        InitLanguageSelector();
        Loc.LanguageChanged += OnLanguageChanged;

        SourceInitialized += MainWindow_SourceInitialized;
        Closed += MainWindow_Closed;

        _pollTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(200) };
        _pollTimer.Tick += (_, _) => PollState();
        _pollTimer.Start();

        _watchTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _watchTimer.Tick += (_, _) => CheckWatchedProcess();
        if (!string.IsNullOrWhiteSpace(_watchProcessName))
        {
            _watchTimer.Start();
        }

        RenderInitialEmptyState();
    }

    private Brush ResBrush(string key) => (Brush)FindResource(key);

    private static string ExtractLabelPrefix(string template)
    {
        if (string.IsNullOrEmpty(template)) return "";
        int braceIdx = template.IndexOf('{');
        string head = braceIdx >= 0 ? template[..braceIdx] : template;
        int colonIdx = head.LastIndexOfAny(new[] { ':', '：' });
        if (colonIdx > 0) head = head[..colonIdx];
        int parenIdx = head.LastIndexOf('(');
        if (parenIdx > 0 && !head[parenIdx..].Contains(')'))
            head = head[..parenIdx];
        return head.Trim();
    }

    private void InitLanguageSelector()
    {
        _suppressUiEvents = true;
        try
        {
            CmbLanguage.ItemsSource = Loc.LanguageOptions;
            var selected = Loc.LanguageOptions.FirstOrDefault(o =>
                string.Equals(o.Code, Loc.SelectionMode, StringComparison.OrdinalIgnoreCase))
                ?? Loc.LanguageOptions.FirstOrDefault();
            CmbLanguage.SelectedItem = selected;
        }
        finally
        {
            _suppressUiEvents = false;
        }
    }

    private void OnLanguageChanged(string newCulture)
    {
        Dispatcher.Invoke(() =>
        {
            _catalogSignature = "";
            if (_hasReceivedState)
            {
                ApplyStateToUi(_lastState);
            }
            else
            {
                RenderInitialEmptyState();
            }
        });
    }

    private void SetConnectionVisual(bool alive, string badgeText)
    {
        ConnectionBadge.Text = badgeText;
        if (alive)
        {
            StatusDot.Fill = ResBrush("SemanticSuccess");
            MiniDot.Fill = ResBrush("SemanticSuccess");
            ConnectionPill.Background = ResBrush("SemanticSuccessSoft");
            ConnectionPill.BorderBrush = ResBrush("SemanticSuccessBorder");
            ConnectionBadge.Foreground = ResBrush("SemanticSuccess");
        }
        else
        {
            StatusDot.Fill = ResBrush("AccentGold");
            MiniDot.Fill = ResBrush("AccentGold");
            ConnectionPill.Background = ResBrush("BgPillNeutral");
            ConnectionPill.BorderBrush = ResBrush("BorderSubtle");
            ConnectionBadge.Foreground = ResBrush("TextSecondary");
        }
    }

    private void SetFooterStatus(string text, bool isError = false, bool isSuccess = false)
    {
        TxtStatusMsg.Text = text;
        if (isError)
        {
            FooterStatusDot.Fill = ResBrush("SemanticDanger");
            TxtStatusMsg.Foreground = ResBrush("SemanticDangerText");
        }
        else if (isSuccess)
        {
            FooterStatusDot.Fill = ResBrush("SemanticSuccess");
            TxtStatusMsg.Foreground = ResBrush("TextPrimary");
        }
        else
        {
            FooterStatusDot.Fill = ResBrush("TextMuted");
            TxtStatusMsg.Foreground = ResBrush("TextSecondary");
        }
    }

    private void RenderInitialEmptyState()
    {
        SetConnectionVisual(false, File.Exists(_stateFile) ? Loc.Get("conn_connecting") : Loc.Get("conn_waiting_game"));
        SetFooterStatus(Loc.Get("footer_waiting"));

        BoxNoGlasses.Visibility = Visibility.Visible;
        GlassCardsGrid.Children.Clear();

        TxtPlayerAlcohol.Text = Loc.Get("lbl_not_in_battle");
        TxtPlayerAlcohol.Foreground = ResBrush("TextMuted");
        TxtPlayerAlcohol.FontSize = 13;
        BadgePlayerBusted.Visibility = Visibility.Collapsed;

        TxtFamAlcohol.Text = Loc.Get("lbl_not_in_battle");
        TxtFamAlcohol.Foreground = ResBrush("TextMuted");
        TxtFamAlcohol.FontSize = 13;
        BadgeFamBusted.Visibility = Visibility.Collapsed;
        BadgeFamOverkill.Visibility = Visibility.Collapsed;

        // Tab 2 KPIs
        TxtMetaLevelVal.Text = "Lv.1";
        TxtMetaLevelMax.Text = " / 20";
        TxtMetaCoinsVal.Text = "0";
        TxtMetaLPVal.Text = "0";
        TxtMetaLPVal.Foreground = ResBrush("TextPrimary");
        TxtMetaLPMax.Text = " / 3";
        TxtMetaAlcMaxVal.Text = "0";

        // Tab 3 Challenge
        TxtChallengeMode.Text = Loc.Get("lbl_mode_normal");
        SetChallengeUnlockedBadge(false);
        TxtChallengeRoundNum.Text = "0";
        TxtChallengeCleared.Text = "Cleared = 0";
        TxtNormalLevelRound.Text = Loc.Format("lbl_normal_level_round", 1, 0, 0);

        // Tab 4 Hand
        TxtCurrentHand.Text = Loc.Get("lbl_hand_empty");
        TxtCurrentHand.Foreground = ResBrush("TextMuted");

        // Tab 5 Story
        TxtOneNightLabel.Text = ExtractLabelPrefix(Loc.Get("lbl_one_night"));
        TxtOneNightVal.Text = "0";
        TxtOneNightTarget.Text = " / 3";

        TxtPaintingsLabel.Text = ExtractLabelPrefix(Loc.Get("lbl_paintings"));
        TxtPaintingsVal.Text = "0";
        TxtPaintingsList.Text = Loc.Get("lbl_none");

        TxtKeyItems.Text = Loc.Format("lbl_key_items", Loc.Get("lbl_none"));
        TxtEverKeys.Visibility = Visibility.Collapsed;

        RenderMiscFlags(false, false, false, false, false);
        TxtSoulsHeader.Text = Loc.Get("lbl_souls_empty");
        TxtSoulsBody.Text = Loc.Get("lbl_none");

        UpdateEndingsView(new HashSet<int>());
    }

    private void SetChallengeUnlockedBadge(bool unlocked)
    {
        TxtChallengeUnlocked.Text = unlocked ? Loc.Get("lbl_challenge_unlocked_yes") : Loc.Get("lbl_challenge_unlocked_no");
        if (unlocked)
        {
            BadgeChallengeUnlocked.Background = ResBrush("SemanticSuccessSoft");
            BadgeChallengeUnlocked.BorderBrush = ResBrush("SemanticSuccessBorder");
            TxtChallengeUnlocked.Foreground = ResBrush("SemanticSuccess");
        }
        else
        {
            BadgeChallengeUnlocked.Background = ResBrush("BgPillNeutral");
            BadgeChallengeUnlocked.BorderBrush = ResBrush("BorderSubtle");
            TxtChallengeUnlocked.Foreground = ResBrush("TextSecondary");
        }
    }

    private void MainWindow_SourceInitialized(object? sender, EventArgs e)
    {
        var helper = new WindowInteropHelper(this);
        var src = HwndSource.FromHwnd(helper.Handle);
        src?.AddHook(WndProc);
        RegisterHotKey(helper.Handle, HOTKEY_ID_F1, 0, VK_F1);
        RegisterHotKey(helper.Handle, HOTKEY_ID_INS, 0, VK_INSERT);
    }

    private void MainWindow_Closed(object? sender, EventArgs e)
    {
        Loc.LanguageChanged -= OnLanguageChanged;
        var helper = new WindowInteropHelper(this);
        UnregisterHotKey(helper.Handle, HOTKEY_ID_F1);
        UnregisterHotKey(helper.Handle, HOTKEY_ID_INS);
    }

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == WM_HOTKEY && (wParam.ToInt32() == HOTKEY_ID_F1 || wParam.ToInt32() == HOTKEY_ID_INS))
        {
            ToggleVisibility();
            handled = true;
        }
        return IntPtr.Zero;
    }

    private void ToggleVisibility()
    {
        if (IsVisible)
        {
            Hide();
        }
        else
        {
            Show();
            if (_isCollapsed) SetCollapsed(false);
            Topmost = true;
        }
    }

    private void SetCollapsed(bool collapsed)
    {
        _isCollapsed = collapsed;
        if (collapsed)
        {
            FullPanel.Visibility = Visibility.Collapsed;
            MiniPill.Visibility = Visibility.Visible;
            Width = CollapsedWidth;
            Height = CollapsedHeight;
        }
        else
        {
            MiniPill.Visibility = Visibility.Collapsed;
            FullPanel.Visibility = Visibility.Visible;
            Width = ExpandedWidth;
            Height = ExpandedHeight;
        }
    }

    private void CheckWatchedProcess()
    {
        if (string.IsNullOrWhiteSpace(_watchProcessName)) return;
        try
        {
            var procs = Process.GetProcessesByName(_watchProcessName);
            if (procs.Length == 0)
            {
                Application.Current.Shutdown();
                Environment.Exit(0);
            }
        }
        catch { }
    }

    private void SendCommand(object payload)
    {
        try
        {
            _cmdSeq++;
            var dict = JsonSerializer.Deserialize<Dictionary<string, object?>>(JsonSerializer.Serialize(payload))
                       ?? new Dictionary<string, object?>();
            dict["seq"] = _cmdSeq;
            string json = JsonSerializer.Serialize(dict);
            string tmp = _cmdFile + ".tmp";
            File.WriteAllText(tmp, json, new UTF8Encoding(false));
            File.Move(tmp, _cmdFile, true);
        }
        catch (Exception ex)
        {
            SetFooterStatus(Loc.Format("err_cmd_send", ex.Message), isError: true);
        }
    }

    private void PollState()
    {
        if (!File.Exists(_stateFile))
        {
            SetConnectionVisual(false, Loc.Get("conn_waiting_game"));
            return;
        }

        try
        {
            string raw;
            using (var fs = new FileStream(_stateFile, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (var sr = new StreamReader(fs, Encoding.UTF8))
            {
                raw = sr.ReadToEnd();
            }
            if (string.IsNullOrWhiteSpace(raw)) return;

            var snap = JsonSerializer.Deserialize<StateSnapshot>(raw);
            if (snap == null) return;
            _lastState = snap;
            _hasReceivedState = true;
            if (snap.LastCmdSeq > _cmdSeq) _cmdSeq = snap.LastCmdSeq;

            // Auto-sync UI language with the game's active language (when in Auto mode)
            if (!string.IsNullOrWhiteSpace(snap.GameCulture))
            {
                Loc.SyncGameCulture(snap.GameCulture);
            }

            ApplyStateToUi(snap);
        }
        catch (IOException)
        {
            // Transient file swap lock; retry next tick
        }
        catch (JsonException ex)
        {
            SetFooterStatus(Loc.Format("err_parse_state", ex.Message), isError: true);
        }
        catch (Exception ex)
        {
            SetFooterStatus(Loc.Format("err_sync_state", ex.Message), isError: true);
        }
    }

    private string FormatStatusMessage(StateSnapshot s)
    {
        if (s.LastStatus != null && !string.IsNullOrWhiteSpace(s.LastStatus.Key))
        {
            object?[] args = s.LastStatus.Args.Cast<object?>().ToArray();
            return Loc.Format(s.LastStatus.Key, args);
        }
        if (!string.IsNullOrWhiteSpace(s.LastMsg))
            return s.LastMsg;
        return Loc.Get("status_ready");
    }

    private void ApplyStateToUi(StateSnapshot s)
    {
        _suppressUiEvents = true;
        try
        {
            long age = DateTimeOffset.UtcNow.ToUnixTimeSeconds() - s.Ts;
            bool alive = age <= 5;
            string badgeText = !alive
                ? Loc.Get("conn_waiting_sync")
                : (s.Story.InSearch && !s.Battle.Active
                    ? Loc.Get("conn_in_search")
                    : (s.Battle.Active ? Loc.Format("conn_in_battle", s.Battle.Turn) : Loc.Get("conn_connected")));
            SetConnectionVisual(alive, badgeText);

            SetFooterStatus(FormatStatusMessage(s), isSuccess: alive);

            // Toggles
            ChkRevealGlasses.IsChecked = s.Toggles.RevealGlasses;
            ChkLockPlayerZero.IsChecked = s.Toggles.LockPlayerZero;
            ChkFreeReroll.IsChecked = s.Toggles.FreeReroll;

            // Tab 1: Glasses
            RenderGlasses(s.Battle.Glasses);

            // Tab 1: Player & Femme alcohol
            if (s.Battle.Active)
            {
                BarPlayerAlcohol.Maximum = Math.Max(1, s.Battle.PlayerMax);
                BarPlayerAlcohol.Value = Math.Min(BarPlayerAlcohol.Maximum, Math.Max(0, s.Battle.PlayerAlcohol));
                TxtPlayerAlcohol.Text = Loc.Format("lbl_player_alc", s.Battle.PlayerAlcohol, s.Battle.PlayerMax);
                TxtPlayerAlcohol.Foreground = ResBrush("TextPrimary");
                TxtPlayerAlcohol.FontSize = 16;

                if (s.Battle.PlayerBusted)
                {
                    TxtPlayerBustedTag.Text = Loc.Get("lbl_busted_tag").Trim(' ', '[', ']');
                    BadgePlayerBusted.Visibility = Visibility.Visible;
                }
                else
                {
                    BadgePlayerBusted.Visibility = Visibility.Collapsed;
                }

                BarFamAlcohol.Maximum = Math.Max(1, s.Battle.FamMax);
                BarFamAlcohol.Value = Math.Min(BarFamAlcohol.Maximum, Math.Max(0, s.Battle.FamAlcohol));
                TxtFamAlcohol.Text = Loc.Format("lbl_fam_alc", s.Battle.FamAlcohol, s.Battle.FamMax);
                TxtFamAlcohol.Foreground = ResBrush("TextPrimary");
                TxtFamAlcohol.FontSize = 16;

                if (s.Battle.FamBusted)
                {
                    TxtFamBustedTag.Text = Loc.Get("lbl_busted_tag").Trim(' ', '[', ']');
                    BadgeFamBusted.Visibility = Visibility.Visible;
                }
                else
                {
                    BadgeFamBusted.Visibility = Visibility.Collapsed;
                }

                bool isOverkill = s.Story.FamOverkill || (s.Battle.FamMax > 0 && s.Battle.FamAlcohol >= s.Battle.FamMax + s.Battle.OverkillMargin);
                BadgeFamOverkill.Visibility = Visibility.Visible;
                if (isOverkill)
                {
                    TxtFamOverkillBadge.Text = Loc.Get("badge_overkill_reached");
                    TxtFamOverkillBadge.Foreground = ResBrush("SemanticSuccess");
                    BadgeFamOverkill.Background = ResBrush("SemanticSuccessSoft");
                    BadgeFamOverkill.BorderBrush = ResBrush("SemanticSuccessBorder");
                }
                else
                {
                    TxtFamOverkillBadge.Text = Loc.Format("badge_overkill_need", s.Battle.FamMax + s.Battle.OverkillMargin);
                    TxtFamOverkillBadge.Foreground = ResBrush("AccentGold");
                    BadgeFamOverkill.Background = ResBrush("AccentGoldSoft");
                    BadgeFamOverkill.BorderBrush = ResBrush("AccentGoldBorder");
                }
            }
            else
            {
                BarPlayerAlcohol.Value = 0;
                TxtPlayerAlcohol.Text = Loc.Get("lbl_not_in_battle");
                TxtPlayerAlcohol.Foreground = ResBrush("TextMuted");
                TxtPlayerAlcohol.FontSize = 13;
                BadgePlayerBusted.Visibility = Visibility.Collapsed;

                BarFamAlcohol.Value = 0;
                TxtFamAlcohol.Text = Loc.Get("lbl_not_in_battle");
                TxtFamAlcohol.Foreground = ResBrush("TextMuted");
                TxtFamAlcohol.FontSize = 13;
                BadgeFamBusted.Visibility = Visibility.Collapsed;
                BadgeFamOverkill.Visibility = Visibility.Collapsed;
            }

            // Tab 2: Meta KPIs
            TxtMetaLevelVal.Text = $"Lv.{s.Progress.PlayerLevel}";
            TxtMetaLevelMax.Text = $" / {s.Progress.MaxPlayerLevel}";
            TxtMetaCoinsVal.Text = s.Progress.Coins.ToString("N0");
            TxtMetaLPVal.Text = s.Progress.Lp.ToString();
            TxtMetaLPVal.Foreground = s.Progress.Lp <= 0 ? ResBrush("SemanticDanger") : ResBrush("TextPrimary");
            TxtMetaLPMax.Text = $" / {s.Progress.MaxLp}";
            TxtMetaAlcMaxVal.Text = s.Progress.AlcoholMax.ToString();

            // Tab 3: Challenge
            TxtChallengeMode.Text = s.Progress.InChallenge ? Loc.Get("lbl_mode_challenge") : Loc.Get("lbl_mode_normal");
            TxtChallengeMode.Foreground = s.Progress.InChallenge ? ResBrush("AccentGold") : ResBrush("TextPrimary");
            SetChallengeUnlockedBadge(s.Progress.ChallengeUnlocked);
            TxtChallengeRoundNum.Text = s.Progress.ChallengeBattleRound.ToString();
            int challengeCleared = s.Progress.InChallenge ? s.Progress.LevelWinCount : s.Progress.ClearedRound;
            TxtChallengeCleared.Text = $"Cleared = {challengeCleared}";
            TxtNormalLevelRound.Text = Loc.Format("lbl_normal_level_round", s.Progress.GameLevel, s.Progress.CurrentRound, s.Progress.LevelWinCount);

            // Tab 4: Hand & Catalogs
            if (s.Progress.HandCards.Count == 0)
            {
                TxtCurrentHand.Text = Loc.Get("lbl_hand_empty");
                TxtCurrentHand.Foreground = ResBrush("TextMuted");
            }
            else
            {
                string sealedTag = Loc.Get("tag_sealed");
                string faceDownTag = Loc.Get("tag_facedown");
                var names = s.Progress.HandCards.Select(c =>
                    c.Name + (c.Sealed ? sealedTag : "") + (c.FaceDown ? faceDownTag : ""));
                TxtCurrentHand.Text = Loc.Format("lbl_hand_items", s.Progress.HandCards.Count, string.Join(" / ", names));
                TxtCurrentHand.Foreground = ResBrush("TextPrimary");
            }

            string catSig = $"{Loc.CurrentCulture}|{s.Catalog.Drinks.Count}:{s.Catalog.Skills.Count}:{s.Catalog.KeyItems.Count}|" +
                            string.Join(",", s.Catalog.Skills.Select(x => $"{x.Id}:{x.Rank}:{x.Name}")) + "|" +
                            string.Join(",", s.Catalog.Drinks.Select(x => $"{x.Id}:{x.Unlocked}:{x.Name}")) + "|" +
                            string.Join(",", s.Catalog.KeyItems.Select(x => $"{x.Id}:{x.Name}"));
            if (catSig != _catalogSignature)
            {
                _catalogSignature = catSig;
                RefreshComboBoxes(s.Catalog);
            }

            // Tab 5: Story & Endings
            var keyNameMap = s.Catalog.KeyItems.ToDictionary(k => k.Id, k => k.Name);
            string MapKey(string id) => keyNameMap.TryGetValue(id, out var n) ? n : id;
            string MapPainting(string id) => id switch
            {
                "BarPainting" => Loc.Get("painting_bar"),
                "FamRoomPainting" => Loc.Get("painting_fam_room"),
                "ToiletPainting" => Loc.Get("painting_toilet"),
                _ => id
            };

            string sep = Loc.CurrentCulture is "zh-Hans" or "zh-Hant" or "ja" ? "、" : ", ";

            TxtOneNightLabel.Text = ExtractLabelPrefix(Loc.Get("lbl_one_night"));
            TxtOneNightVal.Text = s.Story.OneNightCount.ToString();
            TxtOneNightVal.Foreground = s.Story.OneNightCount >= s.Story.OneNightTarget
                ? ResBrush("SemanticSuccess") : ResBrush("TextPrimary");
            TxtOneNightTarget.Text = $" / {s.Story.OneNightTarget}";

            TxtPaintingsLabel.Text = ExtractLabelPrefix(Loc.Get("lbl_paintings"));
            TxtPaintingsVal.Text = s.Story.SeenPaintings.Count.ToString();
            TxtPaintingsVal.Foreground = s.Story.SeenPaintings.Count >= 3
                ? ResBrush("SemanticSuccess") : ResBrush("TextPrimary");
            TxtPaintingsList.Text = s.Story.SeenPaintings.Count > 0
                ? string.Join(sep, s.Story.SeenPaintings.Select(MapPainting))
                : Loc.Get("lbl_none");

            TxtKeyItems.Text = Loc.Format("lbl_key_items",
                s.Story.OwnedKeys.Count > 0 ? string.Join(sep, s.Story.OwnedKeys.Select(MapKey)) : Loc.Get("lbl_none"));
            TxtKeyItems.Foreground = s.Story.OwnedKeys.Count > 0 ? ResBrush("AccentGold") : ResBrush("TextSecondary");

            if (s.Story.EverKeys.Count > 0)
            {
                TxtEverKeys.Text = Loc.Format("lbl_ever_keys", string.Join(sep, s.Story.EverKeys.Select(MapKey))).Trim();
                TxtEverKeys.Visibility = Visibility.Visible;
            }
            else
            {
                TxtEverKeys.Visibility = Visibility.Collapsed;
            }

            RenderMiscFlags(
                s.Story.FamInRoom,
                s.Story.FamMorningTalk,
                s.Story.FamDocsRead,
                s.Story.RabbitMemo,
                s.Story.TrickOverusePending);

            if (s.Story.AcquiredSouls.Count == 0)
            {
                TxtSoulsHeader.Text = Loc.Get("lbl_souls_empty");
                TxtSoulsBody.Text = Loc.Get("lbl_none");
            }
            else
            {
                string fullList = Loc.Format("lbl_souls_list", s.Story.AcquiredSouls.Count, "");
                TxtSoulsHeader.Text = fullList.TrimEnd(' ', ':', '：');
                var soulTags = s.Story.AcquiredSouls.Select(x => $"{x.Name}×{x.Count}");
                TxtSoulsBody.Text = string.Join(sep, soulTags);
            }

            UpdateEndingsView(s.Story.AchievedEndings.ToHashSet());
        }
        finally
        {
            _suppressUiEvents = false;
        }
    }

    private void RenderMiscFlags(bool famInRoom, bool morningTalk, bool docsRead, bool rabbitMemo, bool trickAlert)
    {
        FlagsWrapPanel.Children.Clear();
        string formatted = Loc.Format("lbl_misc_flags",
            famInRoom ? Loc.Get("val_yes") : Loc.Get("val_no"),
            morningTalk ? Loc.Get("val_yes") : Loc.Get("val_no"),
            docsRead ? Loc.Get("val_yes") : Loc.Get("val_no"),
            rabbitMemo ? Loc.Get("val_obtained") : Loc.Get("val_not_obtained"),
            trickAlert ? Loc.Get("val_alert") : Loc.Get("val_safe"));

        bool[] states = { famInRoom, morningTalk, docsRead, rabbitMemo, trickAlert };
        string[] parts = formatted.Split('|', StringSplitOptions.RemoveEmptyEntries);

        for (int i = 0; i < parts.Length; i++)
        {
            string part = parts[i].Trim();
            bool isActive = i < states.Length && states[i];
            bool isAlert = i == 4 && trickAlert;

            Brush bg = isAlert
                ? ResBrush("SemanticDangerSoft")
                : (isActive ? ResBrush("AccentGoldSoft") : ResBrush("BgElevated"));
            Brush border = isAlert
                ? ResBrush("SemanticDangerBorder")
                : (isActive ? ResBrush("AccentGoldBorder") : ResBrush("BorderSubtle"));
            Brush fg = isAlert
                ? ResBrush("SemanticDangerText")
                : (isActive ? ResBrush("AccentGold") : ResBrush("TextSecondary"));

            var pill = new Border
            {
                Background = bg,
                BorderBrush = border,
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(5),
                Padding = new Thickness(8, 3, 8, 3),
                Margin = new Thickness(0, 0, 5, 5),
                Child = new TextBlock
                {
                    Text = part,
                    FontSize = 11,
                    FontWeight = isActive || isAlert ? FontWeights.SemiBold : FontWeights.Normal,
                    Foreground = fg
                }
            };
            FlagsWrapPanel.Children.Add(pill);
        }
    }

    private static string ResolveGlassSlotLabel(GlassInfo g)
    {
        return g.SlotKey switch
        {
            "left" => Loc.Get("glass_slot_left"),
            "center" => Loc.Get("glass_slot_center"),
            "right" => Loc.Get("glass_slot_right"),
            "num" => Loc.Format("glass_slot_num", g.SlotNum > 0 ? g.SlotNum : g.Index + 1),
            _ => !string.IsNullOrWhiteSpace(g.Slot) ? g.Slot : Loc.Format("glass_slot_num", g.Index + 1)
        };
    }

    private static string ResolveGlassSelectedBy(GlassInfo g)
    {
        return g.SelectedByKey switch
        {
            "none" => Loc.Get("glass_sel_none"),
            "player" => Loc.Get("glass_sel_player"),
            "fam" => Loc.Get("glass_sel_fam"),
            "other" => Loc.Get("glass_sel_other"),
            _ => !string.IsNullOrWhiteSpace(g.SelectedBy) ? g.SelectedBy : Loc.Get("glass_sel_none")
        };
    }

    private void RenderGlasses(List<GlassInfo> glasses)
    {
        GlassCardsGrid.Children.Clear();
        if (glasses.Count == 0)
        {
            BoxNoGlasses.Visibility = Visibility.Visible;
            return;
        }
        BoxNoGlasses.Visibility = Visibility.Collapsed;

        for (int i = 0; i < Math.Min(3, glasses.Count); i++)
        {
            var g = glasses[i];
            bool highProof = g.EffectiveAlcohol >= 7;
            bool picked = g.SelectedByKey is "player" or "fam" or "other";

            var card = new Border
            {
                Background = highProof
                    ? new SolidColorBrush(Color.FromRgb(0x2B, 0x1E, 0x29))
                    : ResBrush("BgElevated"),
                BorderBrush = highProof
                    ? ResBrush("SemanticDangerBorder")
                    : (picked ? ResBrush("AccentGoldBorder") : ResBrush("BorderSubtle")),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(8),
                Padding = new Thickness(8, 9, 8, 9),
                Margin = new Thickness(i == 0 ? 0 : 4, 0, i == 2 ? 0 : 4, 0)
            };

            string drinkName = string.IsNullOrWhiteSpace(g.Name) ? Loc.Get("glass_unknown_drink") : g.Name;

            var sp = new StackPanel();
            sp.Children.Add(new TextBlock
            {
                Text = $"{ResolveGlassSlotLabel(g)} · {ResolveGlassSelectedBy(g)}",
                FontSize = 10.5,
                FontWeight = picked ? FontWeights.SemiBold : FontWeights.Normal,
                Foreground = picked ? ResBrush("AccentGold") : ResBrush("TextSecondary"),
                HorizontalAlignment = HorizontalAlignment.Center,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            sp.Children.Add(new TextBlock
            {
                Text = Loc.Format("glass_proof_val", g.EffectiveAlcohol),
                FontSize = 22,
                FontWeight = FontWeights.Bold,
                Foreground = highProof ? ResBrush("SemanticDanger") : ResBrush("AccentGold"),
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 4, 0, 3)
            });
            sp.Children.Add(new TextBlock
            {
                Text = drinkName,
                FontSize = 12,
                FontWeight = FontWeights.SemiBold,
                Foreground = ResBrush("TextPrimary"),
                TextTrimming = TextTrimming.CharacterEllipsis,
                HorizontalAlignment = HorizontalAlignment.Center,
                ToolTip = drinkName
            });
            string detail = g.Multiplier > 1.01
                ? Loc.Format("glass_detail_mult", g.BaseAlcohol, g.Multiplier.ToString("0.#"))
                : (g.BlessingCount > 0
                    ? Loc.Format("glass_detail_bless", g.BaseAlcohol, g.BlessingCount)
                    : Loc.Format("glass_detail_base", g.BaseAlcohol));
            sp.Children.Add(new TextBlock
            {
                Text = detail,
                FontSize = 10.5,
                Foreground = ResBrush("TextMuted"),
                HorizontalAlignment = HorizontalAlignment.Center,
                TextTrimming = TextTrimming.CharacterEllipsis,
                Margin = new Thickness(0, 2, 0, 0)
            });

            card.Child = sp;
            Grid.SetColumn(card, i);
            GlassCardsGrid.Children.Add(card);
        }
    }

    private void RefreshComboBoxes(CatalogState cat)
    {
        var prevSkillId = (CmbSkills.SelectedItem as SkillCatalogItem)?.Id;
        CmbSkills.ItemsSource = null;
        CmbSkills.ItemsSource = cat.Skills;
        if (prevSkillId.HasValue)
            CmbSkills.SelectedItem = cat.Skills.FirstOrDefault(x => x.Id == prevSkillId.Value);
        if (CmbSkills.SelectedIndex < 0 && cat.Skills.Count > 0) CmbSkills.SelectedIndex = 0;

        var prevDrinkId = (CmbDrinks.SelectedItem as DrinkCatalogItem)?.Id;
        CmbDrinks.ItemsSource = null;
        CmbDrinks.ItemsSource = cat.Drinks;
        if (prevDrinkId.HasValue)
            CmbDrinks.SelectedItem = cat.Drinks.FirstOrDefault(x => x.Id == prevDrinkId.Value);
        if (CmbDrinks.SelectedIndex < 0 && cat.Drinks.Count > 0) CmbDrinks.SelectedIndex = 0;

        var prevKeyId = (CmbKeyItems.SelectedItem as KeyCatalogItem)?.Id;
        CmbKeyItems.ItemsSource = null;
        CmbKeyItems.ItemsSource = cat.KeyItems;
        if (prevKeyId != null)
            CmbKeyItems.SelectedItem = cat.KeyItems.FirstOrDefault(x => x.Id == prevKeyId);
        if (CmbKeyItems.SelectedIndex < 0 && cat.KeyItems.Count > 0) CmbKeyItems.SelectedIndex = 0;
    }

    private void UpdateEndingsView(HashSet<int> achieved)
    {
        var green = ResBrush("SemanticSuccess");
        var greenSoft = ResBrush("SemanticSuccessSoft");
        var greenBorder = ResBrush("SemanticSuccessBorder");
        var muted = ResBrush("TextMuted");
        var secondary = ResBrush("TextSecondary");
        var primary = ResBrush("TextPrimary");
        var pillNeutral = ResBrush("BgPillNeutral");
        var borderSubtle = ResBrush("BorderSubtle");
        var bgElevated = ResBrush("BgElevated");
        var achievedRowBg = new SolidColorBrush(Color.FromRgb(0x21, 0x26, 0x2B));
        var unachievedTitle = new SolidColorBrush(Color.FromRgb(0xD2, 0xCC, 0xDE));

        string doneLabel = Loc.Get("badge_achieved");
        string lockedLabel = Loc.Get("badge_unachieved");

        EndingRowVm MakeRow(int id, string title, string hint, bool ok) => new()
        {
            Id = id,
            Title = title,
            Hint = hint,
            StatusBadge = ok ? doneLabel : lockedLabel,
            StatusColor = ok ? green : muted,
            BadgeBackground = ok ? greenSoft : pillNeutral,
            BadgeBorder = ok ? greenBorder : borderSubtle,
            RowBackground = ok ? achievedRowBg : bgElevated,
            RowBorder = ok ? greenBorder : borderSubtle,
            TitleColor = ok ? primary : unachievedTitle,
            HintColor = ok ? secondary : muted
        };

        var rows = new List<EndingRowVm>();
        foreach (int id in KnownEndingIds)
        {
            bool ok = achieved.Contains(id);
            rows.Add(MakeRow(id, Loc.Get($"ed_{id}_title"), Loc.Get($"ed_{id}_hint"), ok));
        }

        foreach (int id in achieved.OrderBy(x => x))
        {
            if (!KnownEndingIds.Contains(id))
            {
                rows.Add(MakeRow(id, $"ED#{id:00}", Loc.Get("ending_unknown_hint"), true));
            }
        }

        int total = Math.Max(11, achieved.Count);
        TxtEndingsHeader.Text = ExtractLabelPrefix(Loc.Get("lbl_endings_header"));
        TxtEndingsCountBadge.Text = $"{achieved.Count} / {total}";
        BarEndingsProgress.Maximum = total;
        BarEndingsProgress.Value = achieved.Count;
        ListEndings.ItemsSource = rows;
    }

    // ==================== Language Selector ====================
    private void CmbLanguage_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressUiEvents) return;
        if (CmbLanguage.SelectedItem is LanguageOption opt)
        {
            Loc.SetSelectionMode(opt.Code, persist: true);
        }
    }

    // ==================== Window Chrome ====================
    private void TitleBar_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton == MouseButton.Left) DragMove();
    }
    private void MiniPill_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton == MouseButton.Left) DragMove();
    }
    private void BtnCollapse_Click(object sender, RoutedEventArgs e) => SetCollapsed(true);
    private void BtnExpand_Click(object sender, RoutedEventArgs e) => SetCollapsed(false);
    private void BtnHide_Click(object sender, RoutedEventArgs e) => Hide();
    private void BtnQuit_Click(object sender, RoutedEventArgs e) => Application.Current.Shutdown();

    // ==================== Tab 1 Actions ====================
    private void ChkRevealGlasses_Click(object sender, RoutedEventArgs e)
    {
        if (_suppressUiEvents) return;
        SendCommand(new { action = "set_reveal_glasses", value = ChkRevealGlasses.IsChecked == true });
    }
    private void BtnRevealNow_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "reveal_glasses_now" });

    private void ChkLockPlayerZero_Click(object sender, RoutedEventArgs e)
    {
        if (_suppressUiEvents) return;
        SendCommand(new { action = "set_lock_player_zero", value = ChkLockPlayerZero.IsChecked == true });
    }
    private void BtnPlayerZero_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "player_set_alcohol", value = 0 });
    private void BtnPlayerMinus5_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "player_add_alcohol", value = -5 });
    private void BtnPlayerPlus5_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "player_add_alcohol", value = 5 });
    private void BtnPlayerNextBust_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "player_next_bust" });
    private void BtnPlayerInstantBust_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "player_instant_bust" });
    private void BtnPlayerSetCustom_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtPlayerSetVal.Text.Trim(), out int v))
            SendCommand(new { action = "player_set_alcohol", value = v });
    }

    private void BtnFamZero_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "fam_set_alcohol", value = 0 });
    private void BtnFamMinus5_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "fam_add_alcohol", value = -5 });
    private void BtnFamPlus5_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "fam_add_alcohol", value = 5 });
    private void BtnFamOneAway_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "fam_one_away" });
    private void BtnFamOverkill_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "fam_overkill" });
    private void BtnFamSetCustom_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtFamSetVal.Text.Trim(), out int v))
            SendCommand(new { action = "fam_set_alcohol", value = v });
    }

    // ==================== Tab 2 Actions ====================
    private void BtnMaxLevel_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "max_player_level" });
    private void BtnAddCoins1000_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "add_coins", value = 1000 });
    private void BtnCoins99999_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "set_coins", value = 99999 });
    private void BtnResetLP_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "reset_lp" });
    private void BtnZeroLP_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "set_lp", value = 0 });
    private void BtnSaveGame_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "save_game" });
    private void BtnSetLevel_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtSetLevel.Text.Trim(), out int v)) SendCommand(new { action = "set_player_level", value = v });
    }
    private void BtnSetCoins_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtSetCoins.Text.Trim(), out int v)) SendCommand(new { action = "set_coins", value = v });
    }
    private void BtnSetLP_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtSetLP.Text.Trim(), out int v)) SendCommand(new { action = "set_lp", value = v });
    }
    private void BtnSetAlcMax_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtSetAlcMax.Text.Trim(), out int v)) SendCommand(new { action = "set_alcohol_max", value = v });
    }

    // ==================== Tab 3 Actions ====================
    private void BtnJump98_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "jump_challenge_round", value = 98 });
    private void BtnJump50_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "jump_challenge_round", value = 50 });
    private void BtnUnlockChallenge_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "unlock_challenge" });
    private void BtnJumpCustom_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtJumpRound.Text.Trim(), out int v)) SendCommand(new { action = "jump_challenge_round", value = v });
    }
    private void BtnSetGameLevel_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtSetGameLevel.Text.Trim(), out int v)) SendCommand(new { action = "set_game_level", value = v });
    }
    private void BtnSetWinCount_Click(object sender, RoutedEventArgs e)
    {
        if (int.TryParse(TxtSetWinCount.Text.Trim(), out int v)) SendCommand(new { action = "set_level_win_count", value = v });
    }

    // ==================== Tab 4 Actions ====================
    private void ChkFreeReroll_Click(object sender, RoutedEventArgs e)
    {
        if (_suppressUiEvents) return;
        SendCommand(new { action = "set_free_reroll", value = ChkFreeReroll.IsChecked == true });
    }
    private void BtnRefreshCatalog_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "refresh_catalogs" });
    private void BtnUnlockAllDrinks_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "unlock_all_drinks" });
    private void BtnMaxAllSkills_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "max_all_trick_ranks" });
    private void BtnClearSeals_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "clear_seals" });
    private void BtnClearHand_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "clear_trick_hand" });

    private void BtnQuickPukeyKiss_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "give_trick_card", value = 9 });
    private void BtnQuickBlessing_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "give_trick_card", value = 4 });
    private void BtnQuickTwoHand_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "give_trick_card", value = 2 });
    private void BtnQuickIcePick_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "give_trick_card", value = 3 });

    private void BtnGiveSelectedSkill_Click(object sender, RoutedEventArgs e)
    {
        if (CmbSkills.SelectedItem is SkillCatalogItem sk)
            SendCommand(new { action = "give_trick_card", value = sk.Id });
    }
    private void BtnRankUpSelectedSkill_Click(object sender, RoutedEventArgs e)
    {
        if (CmbSkills.SelectedItem is SkillCatalogItem sk)
            SendCommand(new { action = "set_trick_rank", skill_id = sk.Id, rank = 3 });
    }
    private void BtnAddDrinkDeck_Click(object sender, RoutedEventArgs e)
    {
        if (CmbDrinks.SelectedItem is DrinkCatalogItem d)
            SendCommand(new { action = "add_drink_to_deck", value = d.Id });
    }

    // ==================== Tab 5 Actions ====================
    private void BtnRefreshSouls_Click(object sender, RoutedEventArgs e) => SendCommand(new { action = "refresh_search_souls" });
    private void BtnOneNightMinus_Click(object sender, RoutedEventArgs e) =>
        SendCommand(new { action = "set_one_night_count", value = Math.Max(0, _lastState.Story.OneNightCount - 1) });
    private void BtnOneNightPlus_Click(object sender, RoutedEventArgs e) =>
        SendCommand(new { action = "set_one_night_count", value = _lastState.Story.OneNightCount + 1 });
    private void BtnGrantKey_Click(object sender, RoutedEventArgs e)
    {
        if (CmbKeyItems.SelectedItem is KeyCatalogItem k)
            SendCommand(new { action = "grant_key_item", value = k.Id });
    }
    private void BtnRemoveKey_Click(object sender, RoutedEventArgs e)
    {
        if (CmbKeyItems.SelectedItem is KeyCatalogItem k)
            SendCommand(new { action = "remove_key_item", value = k.Id });
    }
}
