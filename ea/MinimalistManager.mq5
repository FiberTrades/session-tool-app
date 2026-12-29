//+------------------------------------------------------------------+
//|                                           MinimalistManager.mq5  |
//|   Manual trade-management Expert Advisor for MT5.                 |
//|   Single-panel manager with mouse-driven execution.              |
//+------------------------------------------------------------------+
#property copyright "Minimalist Manager"
#property link      "https://www.mql5.com"
#property version   "9.28"
#property description "Minimalist manual trade manager: risk-based lot sizing,"
#property description "hover-to-set stop with min/max clamp, single take-profit,"
#property description "and a draggable break-even line. Discretionary tool -"
#property description "trades are placed by the user, not automatically."
#property strict

#include <Trade/Trade.mqh>

//==================================================================
//  ENUMS
//==================================================================
enum ENUM_RISK_MODE  { RISK_PERCENT, RISK_AMOUNT, RISK_FIXED_LOT };
enum ENUM_ORDER_KIND { OK_MARKET, OK_LIMIT, OK_STOP };
enum ENUM_TP_MODE    { TP_BY_RR, TP_BY_PIPS };
enum ENUM_BEOFF_MODE { BEOFF_BY_PIPS, BEOFF_BY_RR };   // BE offset read as pips or as R
// What one unit of DISTANCE is. "Pips" in every other input and label means this unit.
enum ENUM_DIST_UNIT  { DU_AUTO=0, DU_PIPS=1, DU_POINTS=2, DU_TICKS=3 };
// v8.80 trade copier: what this ACCOUNT does - nothing, trade (the Lead), or copy the Lead (Follow).
enum ENUM_COPY_ROLE  { CR_OFF=0, CR_LEAD=1, CR_FOLLOW=2 };

//==================================================================
//  INPUTS
//==================================================================
input group "===== Trade Setup ====="
input ENUM_ORDER_KIND  InpOrderKind     = OK_MARKET;   // Default order type
input long             InpMagic         = 990088;      // Magic number
input ulong            InpSlippage      = 30;          // Slippage fallback (points) - trades use % of SL

input group "===== Risk ====="
input ENUM_RISK_MODE   InpRiskMode      = RISK_AMOUNT; // Risk mode
input double           InpRiskPercent   = 1.0;         // Risk percentage (%)
input double           InpRiskAmount    = 50.0;        // Risk amount (account currency)
input double           InpFixedLot      = 0.10;        // Fixed lot size
input bool             InpOverrideBal   = false;       // Override account balance?
input double           InpCustomBalance = 0.0;         // Custom balance (if overriding)

input group "===== Stop Loss (pips on forex, points on gold and indices) ====="
input double           InpMinSLpips     = 1.8;         // Minimum SL size (pips on forex, points on gold and indices)
input double           InpMaxSLpips     = 3.8;         // Maximum SL size (pips on forex, points on gold and indices)

input group "===== Take Profit ====="
input ENUM_TP_MODE     InpTPMode        = TP_BY_RR;    // TP measured by RR or pips
input bool             InpTP_On         = true;        // Take-profit enabled
input double           InpTP_Val        = 2.0;         // TP target (RR or pips)
input double           InpTP_Pct        = 100.0;       // % of position to close at TP (rest runs)

input group "===== Break Even ====="
input bool             InpUseBE         = true;        // Show break-even line?
input double           InpBE_RR         = 1.0;         // BE trigger distance (in R)
input ENUM_BEOFF_MODE  InpBE_OffMode    = BEOFF_BY_PIPS; // BE offset measured in pips or R
input double           InpBE_Offset     = 0.5;         // SL offset past entry on BE (pips or R)

input group "===== Panel ====="
input int              InpPanelX        = 8;           // Panel X (from left)
input int              InpPanelY        = 26;          // Panel Y (from top) - 26 since 8.85 (was 22)
input bool             InpStartOpen     = true;        // Start with panel expanded?
input int              InpPanelBodyH    = 0;           // Panel height before it scrolls, px (0 = down to Break-even)

input group "===== Chart Scale ====="
input bool             InpScaleLock     = false;       // Lock chart scale on load (adds padding, free vertical scroll)
input double           InpScalePadPips  = 50.0;        // Padding above & below price (pips) — forex default
input group "===== Hotkeys ====="
input string           InpExecKeyChar   = "O";         // Execution-mode key (type any single letter)
input int              InpKeyExecute    = 13;          // Execute trade (backup) (Enter=13)
input int              InpKeyCancel     = 80;          // Cancel all pending      (P=80)
input int              InpKeyClose      = 67;          // Close all positions     (C=67)
input int              InpKeyRiskOff    = 32;          // Close 50% of each pos   (Space=32)
input int              InpKeySwitch     = 8;           // Switch order type  (HOTKEY DISABLED in code - use panel button)

input group "===== Session Terminal Sync ====="
input string InpSyncToken = "";                         // Your Session Terminal sync token (account id)
input string InpSyncURL   = "https://figozyxoyobixadhqewr.supabase.co/functions/v1/ingest-trade"; // Endpoint
input int    InpSyncDays  = 90;                         // On start, re-scan this many days of history
input string InpLiveURL   = "https://figozyxoyobixadhqewr.supabase.co/functions/v1/live-trade"; // Live status endpoint (private)
input string InpCandlesURL= "https://figozyxoyobixadhqewr.supabase.co/functions/v1/ingest-candles"; // Trade Replay candle endpoint
input bool   InpAppTrade  = false;                      // App trading at first: trades from Session Terminal (v9.02: then the App trading button on the panel)
enum ENUM_BROKER_DST { BDST_AUTO=0, BDST_NONE=1, BDST_US=2, BDST_EU=3 };
input ENUM_BROKER_DST InpBrokerDst = BDST_AUTO;          // Broker server clock: Auto (detect) / No DST / US DST / EU DST

input group "===== Trade Copier ====="
input long   InpCopyMagic   = 990089;                   // Magic number a Follow account gives its copies
input long   InpCopyFrom    = 0;                        // Follow: Lead account login to copy (0 = the one Lead on this PC)
input string InpCopySymbols = "";                       // Follow: symbols named differently, Lead=Follow, e.g. US30=DJ30,NAS100=USTEC

enum ENUM_DST_MODE { DST_AUTO=0, DST_NONE=1, DST_EU=2, DST_US=3, DST_SOUTH=4 };
input group "===== Daily Trade Limit ====="
input int           InpMaxTradesDay = 0;      // Max trades per day (default; also editable on the panel)
input double        InpDayResetUTC  = 0.0;    // Manual STANDARD (winter) UTC offset - used only when Auto is NOT selected (UK 0, Spain 1, NY -5, Tokyo 9, India 5.5)
input ENUM_DST_MODE InpDstMode      = DST_AUTO; // Timezone: Auto (from this PC/VPS clock) / None / EU / US / South (AU-NZ)

//==================================================================
//  COLOURS
//==================================================================
#define COL_TITLE     C'12,12,12'
#define COL_TITLE_ON  C'22,58,42'
#define COL_BODY      C'20,20,20'
#define COL_TAB       C'42,42,42'
#define COL_TAB_ON    C'96,165,250'
#define COL_TXT       clrWhite
#define COL_TXT_DIM   C'136,136,136'
#define COL_HEADER    clrWhite
#define COL_DIV       C'42,42,42'
#define COL_BTN       C'34,34,34'
#define COL_TRADE     C'47,158,106'
#define COL_DANGER    C'210,75,75'
#define COL_WARN      C'199,147,48'
#define COL_EDIT_BG   C'26,26,26'
#define COL_EDIT_TX   clrWhite

// The entry line is the reference the SL preview measures from on pending orders, so it has to be
// legible or a correct 4-pip SL reads as broken. It was C'190,194,200' (light) and got swapped to
// clrSlateGray because light-on-white is invisible - which then made it too dark on a dark chart,
// where it actually lives. Neither constant is right for both, so pick from the chart's own
// background instead of compromising: the light grey is back where it belongs, and a white chart
// still gets something it can show.
#define COL_LINE_ENTRY_DARKBG  C'190,194,200'   // light grey - the original, for a dark chart
#define COL_LINE_ENTRY_LIGHTBG C'105,112,124'   // slate - only for a light/white chart
#define COL_LINE_SL    clrTomato
#define COL_LINE_TP    clrLimeGreen
#define COL_LINE_BE    C'30,120,255'
#define COL_LINE_TS    C'244,114,182'   // trailing trigger, still live
#define COL_LINE_TSD   C'95,95,110'     // trailing trigger already consumed
#define COL_LINE_PC    C'93,202,165'    // v8.87 partial-close trigger, still live (consumed ones use COL_LINE_TSD)

// ---- Refined panel palette (v2.32 redesign) ----
#define COL_PANEL_BG   C'11,13,16'
#define COL_PANEL_CARD C'20,23,28'
#define COL_PANEL_LINE C'34,39,47'
#define COL_PANEL_NAME C'230,237,243'
#define COL_PANEL_SECT C'91,99,109'
#define COL_PANEL_LBL  C'139,147,157'
#define COL_PANEL_BTN  C'28,33,40'
#define COL_PANEL_BTX  C'201,209,217'
#define COL_PANEL_NUMB C'11,13,16'
#define COL_PANEL_NUMX C'230,237,243'
#define COL_PANEL_ACC  C'45,212,167'
#define COL_PANEL_ACCX C'6,37,27'
#define COL_PANEL_OFF  C'33,38,45'
#define COL_PANEL_OFFX C'110,118,129'
#define COL_PANEL_ICON C'110,118,129'
#define COL_PANEL_X    C'192,91,87'
#define COL_PANEL_XBG  C'42,26,28'
#define COL_PANEL_WARN C'209,162,74'

//==================================================================
//  GLOBALS
//==================================================================
CTrade trade;

// Entry-line colour chosen from the chart's own background, so the line is legible on either
// theme without the trader setting anything. Rec. 601 luma; the midpoint split is all that is
// needed here, since the two candidates sit at opposite ends of the range.
color EntryLineColour()
{
   long bg = 0;
   if(!ChartGetInteger(0,CHART_COLOR_BACKGROUND,0,bg)) return COL_LINE_ENTRY_DARKBG;
   int r = (int)( bg        & 0xFF);
   int g = (int)((bg >>  8) & 0xFF);
   int b = (int)((bg >> 16) & 0xFF);
   double luma = 0.299*r + 0.587*g + 0.114*b;
   return (luma > 128.0) ? COL_LINE_ENTRY_LIGHTBG : COL_LINE_ENTRY_DARKBG;
}

// Text drawn straight on the chart - the candle/spread readout and the execution hint: black on a light
// chart, light grey on a dark one. It was always black, which vanished on a black chart (Nestor, 28 Sep
// 2026: "when the background is black i cannot see the spread and the execution text"). Read on every
// draw, so changing the chart's colours carries over at once.
color ChartTextColour()
{
   long bg = 0;
   if(!ChartGetInteger(0,CHART_COLOR_BACKGROUND,0,bg)) return clrBlack;
   int r = (int)( bg        & 0xFF);
   int g = (int)((bg >>  8) & 0xFF);
   int b = (int)((bg >> 16) & 0xFF);
   return (0.299*r + 0.587*g + 0.114*b > 128.0) ? clrBlack : C'190,194,200';
}

// forward declarations
double PositionsSL(int &cnt);
bool   PositionsEntry(double &entry,int &dir);
void   BuildPanel();
void   mkLabelBL(string n,int x,int y,string text,color clr,int fs);
void   RedrawTargets();
void   SaveState();
bool   LoadState();
bool   OverPanel(int x,int y);

// ---- v8.80: scrolling panel + trade copier (state the panel code needs before the copier block) ----
ENUM_COPY_ROLE g_copyRole=CR_OFF;
#define CP_ROWS_MAX 16
string g_cpRowL[]; string g_cpRowV[]; color g_cpRowC[];   // TRADE COPIER card rows below Role
int    CopierRows();
string CopyRoleText();
color  CopyRoleColor();
void   PanelTitle(int x,int y,int maxW);   // v8.85: the account as the panel's title (defined with AccLblName)
void   CopySetRole(ENUM_COPY_ROLE r);
int    g_cpFollowers=0;                        // Lead: follow accounts linked to it (running or not), for Session Terminal
string CpSettingsJson();                       // the copier part of the settings sent to Session Terminal
double CpAccountSize();                        // v9.12: the broker, server and first deposit go with the settings too
double CpFirstDeposit();                       // v9.22: the deposit alone, 0 when none is found
double CpDepositsTotal();                      // v9.23: every deposit, for a personal account's top-ups
string JsonSafe(string v){ StringReplace(v,"\\","/"); StringReplace(v,"\"","'"); StringReplace(v,"\r"," "); StringReplace(v,"\n"," "); return v; }
// Hotkeys on a Follow account (close all, close half, cancel pending) also reach its copies.
bool   CpMine(long mg){ return mg==InpMagic || (g_copyRole==CR_FOLLOW && mg==InpCopyMagic); }
#define PANEL_CARDS 10
int    g_cardOff[PANEL_CARDS];                 // each card's top, measured from the first card
int    g_stops[];                              // scroll positions: card tops, plus rows inside a card taller than the window
bool   g_clipOn=false;                         // BuildPanel is drawing the scrolling body
int    g_clipTop=0, g_clipBot=0, g_scrollY=0;
int    g_panelScroll=0, g_scrollMax=0, g_viewH=0, g_contentH=0;
int    g_trackTop=0, g_trackH=0, g_thumbTop=0, g_thumbH=0;

string PFX     = "MTM_";
string PP      = "MTM_P_";
string LN_ENTRY= "MTM_LINE_ENTRY";
string LN_SL   = "MTM_LINE_SL";
string LN_BE   = "MTM_LINE_BE";
string LN_TP   = "MTM_LINE_TP";
string LN_MSL  = "MTM_LINE_POSSL";   // draggable SL for the LIVE position
string LN_EFILL= "MTM_LINE_EFILL";   // fixed grey line at the actual fill price
string TX_SL   = "MTM_TXT_SL";
string TX_ENTRY= "MTM_TXT_ENTRY";
string TX_EF   = "MTM_TXT_EF";
string TX_TP   = "MTM_TXT_TP";
string TX_BE   = "MTM_TXT_BE";
string LN_TS   = "MTM_LINE_TS";     // trailing triggers, suffixed 0..TS_MAX-1
string TX_TS   = "MTM_TXT_TS";
string LN_PC   = "MTM_LINE_PC";     // v8.87 partial-close triggers, suffixed 0..PC_MAX-1
string TX_PC   = "MTM_TXT_PC";

ENUM_ORDER_KIND g_orderKind;
ENUM_RISK_MODE  g_riskMode;
double g_riskPercent, g_riskAmount, g_fixedLot;
double g_minSL, g_maxSL, g_beOffset, g_beRR;
bool   g_useBE;
ENUM_TP_MODE g_tpMode;
ENUM_BEOFF_MODE g_beOffMode;
bool   g_tpOn[6];
double g_tpVal[6];
double g_tpPct[6];

bool g_panelOpen = true;
double g_ui      = 1.0;   // UI scale = display DPI / 96 (keeps the panel proportional on high-DPI screens)
bool g_active    = true;   // master visual ON/OFF (hides all chart lines when off)
bool g_pausedByLimit = false;   // true when the daily limit auto-paused ACTIVE; auto-cleared on the new day, and a manual ACTIVE toggle clears it too
// PWID drives the whole panel: every control is measured back from its right edge
// (Rend = cardX + cardW - padR), so narrowing this squeezes the LABEL column, not the
// boxes — the 90px controls keep their size and the text beside them loses the room.
// 335 -> 320 leaves ~93px for a label on a two-box row, which still clears the longest
// of them. Go much below 300 and labels start colliding with their controls.
// 320 -> 336 in 8.85 (Nestor, 30 Sep: "make the settings panel a tiny bit wider and move these buttons a tiny bit
// left"), with the controls 20 in from the right edge again (padR), clear of the scroll bar.
int  PX, PY, PWID = 336;
int  g_panelH = 24;
// Raised by EnsureHLine when it CREATES a line, cleared by BuildPanel when it acts on it.
// Foreground objects draw in object-list order, and a newly created line lands at the end of that
// list - on top of a panel that was built earlier. The panel has to be recreated to get back
// above it. (OBJPROP_ZORDER does not do this: the MQL5 reference defines it as priority for
// receiving CHARTEVENT_CLICK, nothing else.)
bool g_panelRelayer = false;
int  g_ruDayTrades = 0;    // v9.28: the account's max trades a day, all symbols together, from Session Terminal ("dn"); 0 = none
int  g_maxTradesDay = 0;   // runtime daily-trade cap (from InpMaxTradesDay, editable on panel)
bool   g_scaleLock    = false;   // chart scale lock on/off (off by default; forex-style padding)
double g_scalePadPips = 50.0;    // pips of air added above and below the visible price range

bool   g_execMode = false;
double g_slSetPips = 0.0;   // SL distance (pips) chosen by hover - held as price drifts
int    g_slSetSide = -1;    // -1 = SL below price (buy), +1 = above (sell)
bool   g_beArmed  = false;

// ---- TRAILING STOPS ----------------------------------------------------------------
// Four independent steps. Each owns a draggable TRIGGER line you put on the structure that
// should move the stop, and a DESTINATION saying where the stop goes when that trigger is
// taken - measured past the entry, so 0 is break-even and 0.5 is half an R in profit. The
// unit is shared by all four: mixing R and pips between steps makes the ladder unreadable,
// which is the only thing a ladder is for.
//
// Steps are revealed one at a time rather than shown as four rows of mostly-off switches, and
// the ladder starts EMPTY: trailing is opt-in, so nobody inherits a stop that moves itself
// without having asked for it. Add T1 grows it, Delete T1 empties it again.
// g_tsCount IS the on/off - step i is live exactly when i < g_tsCount - so there is one piece
// of state to reason about instead of a count and four flags that can disagree. Destinations
// keep their defaults whether or not their step is showing, so removing and re-adding does not
// lose the number.
#define TS_MAX 4
int    g_tsCount = 0;
double g_tsDest[TS_MAX] = {0.0,0.5,1.0,1.5};
double g_tsTrig[TS_MAX];
bool   g_tsFired[TS_MAX];
ENUM_BEOFF_MODE g_tsUnit = BEOFF_BY_RR;
bool   g_tsArmed = false;

// ---- PARTIAL CLOSES (v8.87) ------------------------------------------------------------
// Nestor, 2 Oct 2026: "partial closes ... with also a maximum of 4 times like the trailing stops do".
// The same shape as the trailing ladder: up to four steps, each a draggable TRIGGER line (P1..P4)
// you put where part of the trade should come off, and the share it closes - a % of the ORIGINAL
// size, so 50 then 25 leaves a quarter running to the take profit however the steps fire. Starts
// EMPTY (opt-in); Add P1 grows it, Delete P2 shrinks it. Fresh lines park just beyond the TP, where
// price cannot reach them, until you drag them onto structure.
#define PC_MAX 4
int    g_pcCount = 0;
double g_pcPct[PC_MAX] = {50.0,25.0,25.0,25.0};
double g_pcTrig[PC_MAX];
bool   g_pcFired[PC_MAX];
int    g_pcFails[PC_MAX];
bool   g_pcArmed = false;
ulong  g_pcClosing = 0;   // a position the ladder closed in full (its close event says "pc", not "ea")
double g_seenSL = -1.0, g_seenTP = -1.0;   // v8.87: the open trade's real SL / TP as the EA last drew them
double g_beTrigger= 0.0;
int    g_beDir    = 0;
bool   g_prevLeftDown = false;
int    g_execKey = 79;       // resolved key code
string g_execKeyChar = "O";  // display char for the exec key
bool   g_awaitKey = false;   // true while waiting for the user to press a new key

double g_point, g_pip;
int    g_digits;
double g_volStep, g_volMin, g_volMax;
int    g_volDigits;

// ---- Session Terminal sync ----
#define SYNC_KEY "sb_publishable_h-TrkkVzrGOkwX6LxMDsaQ_hE8540Nv"
#define SYNC_TOKEN_FILE "SessionTool_sync_token.txt"   // remembers the token across re-attaches
ulong  g_syncQueue[];
ulong  g_balQueue[];     // v8.5: withdrawals waiting to be sent (deal tickets)
string g_liveQueue[];   // ready-to-send live-status JSON (open/close), flushed in OnTimer
int    g_liveTries[];   // parallel retry counter per queued event (v4.2: don't lose a card to one blip)
datetime g_liveReAt=0;  // last time open positions were re-announced (v4.3: self-heal the feed after a reset)
ulong  g_lockTk[];      // v8.87: positions whose stop has been announced past the entry...
double g_lockSl[];      //        ...and the stop last announced for each (a trailed stop is announced at every step)
// v8.88: the open trade's running result for Session Terminal's trade card - per position, what was last sent and when
ulong  g_tkTk[]; double g_tkPx[]; uint g_tkMs[]; string g_tkSig[]; bool g_tkBad[]; string g_tkBar[];   // v8.89: + the forming candle last sent
string g_tkLv[];             // v8.98: + the levels (stop, target, ladder) last sent
bool   g_tickOff = false;   // the WebRequest list does not allow the address: stop trying until the EA restarts
// v8.89: the live chart's candles, on the timeframe each open trade was taken on - per timeframe in use, the candle last
// sent for this chart's symbol, and when / whether it failed
#define LB_BARS 240
int g_lbTf[]; datetime g_lbBar[]; uint g_lbMs[]; bool g_lbBad[];
bool   g_syncCatchupPending = false;
datetime g_syncCatchAt = 0;   // last periodic catch-up (v4.5: re-scan history so a close missed in real time self-heals)
bool   g_wasConnected = true; // last-seen broker connection state (v4.5: reconnect/wake -> catch-up immediately)
string g_syncTokenEff = "";   // token actually used: the input if given, else restored from file
// trade-detail captured at entry (stamped to the position id, read back at close)
double g_pendSL=0, g_pendRisk=0, g_pendTPr=0, g_pendTPp=0;
bool   g_pendValid=false;
// Requested SL/TP distances (pips) for the on-fill re-anchor. Stored at order time and
// applied from OnTradeTransaction once the broker confirms the fill - the reliable place
// on a Market-Execution account, where the position does not exist yet inside PlaceTrade.
int    g_reqDir=0;
double g_reqSLpips=0.0, g_reqTPpips=0.0;
bool   g_anchorPending=false;   // set at order time; cleared once the on-fill re-anchor has run
// v9.16 THE AIMED TARGET (27 Oct 2026, Nestor: "wherever i get filled from that point if my tp is supposed to be 20pips i want it to be
// 20pips ... just make it right!"). FTMO's own take profit closed his 20-pip targets at 19.5 (22 and 26 Oct). A target typed in pips or R
// is now this EA's: the moment the price the trade closes at - the bid for a buy, the ask for a sell - reaches the real fill +/- that
// distance, it closes the trade at market. The broker's TP stays on the trade further out (the slippage learned below + 1 pip): a safety
// net for a stopped EA, nothing more. Everything shown - the TP line here and in Session Terminal, the trade's record - is the aimed
// price. Nothing to set: if this account's closes come back short on a symbol (the middle of its last 10), the EA waits that much
// further next time, 0 to 3 pips. A target dragged by hand is aimed at the same way: where it was let go.
string AimKey(ulong tk){ return "STAIM_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+IntegerToString((long)tk); }
double AimOf(ulong tk){ string k=AimKey(tk); return GlobalVariableCheck(k) ? GlobalVariableGet(k) : 0.0; }
double ShownTP(ulong tk,double brokerTP){ double a=AimOf(tk); return (a>0 && brokerTP>0) ? a : brokerTP; }   // what everything shows
// v9.17: the TP this EA put on MT5 for the trade. MT5's TP anywhere else means it was moved in MT5 itself (its chart, the phone app): the
// target is then aimed exactly there.
string AimBKey(ulong tk){ return "STAIMB_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+IntegerToString((long)tk); }
void   AimSetB(ulong tk,double btp){ GlobalVariableSet(AimBKey(tk),btp); }
string AimGKey(string sym,string s){ return "STAIMG_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+sym+"_"+s; }
double AimSlip(string sym)
  {
   int n=(int)GlobalVariableGet(AimGKey(sym,"n")); if(n<=0) return 0.0; if(n>10) n=10;
   double a[]; ArrayResize(a,n);
   for(int i=0;i<n;i++) a[i]=GlobalVariableGet(AimGKey(sym,IntegerToString(i)));
   ArraySort(a);
   double m=(n%2==1) ? a[n/2] : (a[n/2-1]+a[n/2])/2.0;
   return MathMax(0.0,MathMin(3.0,m));
  }
void AimLearn(string sym,double gapPips)   // how far short of the price it was sent at a close filled (+ short, - better)
  {
   if(gapPips<-3.0 || gapPips>3.0) return;
   int i=(int)GlobalVariableGet(AimGKey(sym,"i")), n=(int)GlobalVariableGet(AimGKey(sym,"n"));
   GlobalVariableSet(AimGKey(sym,IntegerToString(i%10)),gapPips);
   GlobalVariableSet(AimGKey(sym,"i"),(i+1)%10);
   GlobalVariableSet(AimGKey(sym,"n"),MathMin(10,n+1));
  }
// The first target on an account+symbol is not aimed blind: once, the slippage is seeded from this account's own MT5 history - its
// latest take profits on the symbol (DEAL_REASON_TP, up to 5, last 120 days), how far each filled short of the TP's price (a better
// fill counts below 0, so it adds nothing). The 70K's FTMO TPs filled 0.5 pip short (22 + 26 Oct 2026). Closes at the aim then take
// over (AimLearn): the seeds sit oldest in the ring of 10, anything already learnt stays newest. Logged once; marked done in "_s".
bool g_aimSeeded=false; uint g_aimSeedAt=0; int g_aimSeedTries=0;
void AimSeed(bool now=false)
  {
   if(g_aimSeeded || g_pip<=0) return;
   if(GlobalVariableCheck(AimGKey(_Symbol,"s"))){ g_aimSeeded=true; return; }
   if(!now && g_aimSeedAt>0 && GetTickCount()-g_aimSeedAt<10000) return;   // a try every 10 s until the history is there
   g_aimSeedAt=GetTickCount();
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return;
   datetime t=TimeCurrent(); if(t<=0) return;
   if(!HistorySelect(t-120*86400,t+86400)) return;
   int tot=HistoryDealsTotal();
   if(tot==0 && ++g_aimSeedTries<30) return;                               // history still loading (or truly empty: given up after 5 min)
   double v[]; int c=0; string seen="";
   for(int k=tot-1;k>=0 && c<5;k--)
     {
      ulong dl=HistoryDealGetTicket(k); if(dl==0) continue;
      if(HistoryDealGetString(dl,DEAL_SYMBOL)!=_Symbol) continue;
      if(HistoryDealGetInteger(dl,DEAL_REASON)!=DEAL_REASON_TP) continue;
      long en=HistoryDealGetInteger(dl,DEAL_ENTRY); if(en!=DEAL_ENTRY_OUT && en!=DEAL_ENTRY_OUT_BY) continue;
      double px=HistoryDealGetDouble(dl,DEAL_PRICE), tp=HistoryDealGetDouble(dl,DEAL_TP);
      if(tp<=0){ ulong od=(ulong)HistoryDealGetInteger(dl,DEAL_ORDER); if(od>0 && HistoryOrderSelect(od)) tp=HistoryOrderGetDouble(od,ORDER_PRICE_OPEN); }
      if(px<=0 || tp<=0) continue;
      // a buy is closed by a sell deal: short by tp - price; a sell by a buy deal: price - tp
      double sh=((HistoryDealGetInteger(dl,DEAL_TYPE)==DEAL_TYPE_SELL) ? tp-px : px-tp)/g_pip;
      if(sh<-3.0 || sh>3.0) continue;
      ArrayResize(v,c+1); v[c++]=sh; seen+=(seen=="" ? "" : ", ")+DoubleToString(sh,1);
     }
   // the ring: the seeds (oldest first), then whatever was learnt already (oldest first), the newest 10 kept
   int n=(int)GlobalVariableGet(AimGKey(_Symbol,"n")), i=(int)GlobalVariableGet(AimGKey(_Symbol,"i")); if(n>10) n=10;
   double old[]; ArrayResize(old,n);
   for(int j=0;j<n;j++) old[j]=GlobalVariableGet(AimGKey(_Symbol,IntegerToString((n<10 ? j : (i+j)%10))));
   if(c>0)
     {
      GlobalVariableSet(AimGKey(_Symbol,"n"),0); GlobalVariableSet(AimGKey(_Symbol,"i"),0);
      for(int j=c-1;j>=0;j--) AimLearn(_Symbol,v[j]);
      for(int j=0;j<n;j++) AimLearn(_Symbol,old[j]);
     }
   GlobalVariableSet(AimGKey(_Symbol,"s"),1); g_aimSeeded=true;
   if(c>0) Print("Session Terminal: target slippage on ",_Symbol," seeded from this account's last ",c," take profit",(c==1?"":"s")," (",seen," pips short",
                 n>0 ? ", with "+IntegerToString(n)+" learnt already" : "",") - next trigger ",DoubleToString(AimSlip(_Symbol),1)," pips past the aim");
   else Print("Session Terminal: no take profit on ",_Symbol," in this account's history - the target slippage starts at ",DoubleToString(AimSlip(_Symbol),1)," pips");
  }
double AimNetPx(){ AimSeed(true); return AimSlip(_Symbol)*g_pip; }   // v9.17: MT5's TP at the EA's trigger - this far past the aim (was + 1 pip)
void   WhySet(ulong id,string why);   // v9.18: below, with the Follow rule - why a position closed, for every chart's close event
void   WhyDrop(ulong id);
ulong  g_aimTk=0, g_aimClosing=0; uint g_aimAt=0;
double g_aimPx=0.0; int g_aimDir=0;   // the price a close at the aim was sent at, and its side: learnt from the fill when it lands
// v9.16: an open trade's aimed target reached by the price it closes at: closed at market, once a second at most; how far short the fill
// came is learned for this symbol (AimLearn). Its target taken off by hand: nothing to aim at.
void AimTick()
  {
   if(g_pip<=0) return;
   AimSeed();   // once: the slippage from this account's own take profits
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i); if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      double aim=AimOf(tk); if(aim<=0) continue;
      double btp=PositionGetDouble(POSITION_TP);
      if(btp<=0){ GlobalVariableDel(AimKey(tk)); GlobalVariableDel(AimBKey(tk)); continue; }
      if(!GlobalVariableCheck(AimBKey(tk))) AimSetB(tk,btp);   // placed before 9.17, or the EA's own change didn't go through: taken as it is
      else if(MathAbs(btp-GlobalVariableGet(AimBKey(tk)))>g_point*0.5)
        {
         aim=btp; GlobalVariableSet(AimKey(tk),aim); AimSetB(tk,btp);
         Print("Session Terminal: TP on #",tk," moved in MT5 to ",DoubleToString(btp,g_digits)," - aimed there");
        }
      int d=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1;
      double px=(d>0) ? SymbolInfoDouble(_Symbol,SYMBOL_BID) : SymbolInfoDouble(_Symbol,SYMBOL_ASK);
      if(px<=0) continue;
      double trig=aim+d*AimSlip(_Symbol)*g_pip;
      if(d*(px-trig)<-g_point*0.5) continue;                         // not there yet
      if(tk==g_aimTk && GetTickCount()-g_aimAt<1000) continue;        // one try a second
      g_aimTk=tk; g_aimAt=GetTickCount(); g_aimClosing=tk; g_aimPx=px; g_aimDir=d; WhySet(tk,"tp");
      trade.LogLevel(LOG_LEVEL_NO); bool ok=trade.PositionClose(tk); trade.LogLevel(LOG_LEVEL_ERRORS);
      // v9.17: MT5's TP sits at the same trigger - if it is closing the trade (the position frozen while it fills, 10029) or closed it
      // first (10036, or gone), there is nothing to say; the TP's fill is learnt when it lands
      if(!ok && (trade.ResultRetcode()==TRADE_RETCODE_POSITION_CLOSED || trade.ResultRetcode()==TRADE_RETCODE_FROZEN || !PositionSelectByTicket(tk))){ g_aimClosing=0; g_aimPx=0.0; WhyDrop(tk); continue; }
      // the fill: the result's price, else its deal's (a demo on 27 Oct 2026 answered 0.00000 for a close that filled at the aim);
      // still unknown, it is learnt when the close itself comes in (OnTradeTransaction)
      double fill=ok ? trade.ResultPrice() : 0.0;
      if(ok && fill<=0 && trade.ResultDeal()>0 && HistoryDealSelect(trade.ResultDeal())) fill=HistoryDealGetDouble(trade.ResultDeal(),DEAL_PRICE);
      if(ok && fill>0){ AimLearn(_Symbol,d*(px-fill)/g_pip); g_aimPx=0.0; }
      Print("Session Terminal: target ",DoubleToString(aim,g_digits)," reached (",(d>0?"bid ":"ask "),DoubleToString(px,g_digits),") - closed at market: ",
            ok ? (fill>0 ? DoubleToString(fill,g_digits) : "filled, price to follow") : "refused ("+IntegerToString((int)trade.ResultRetcode())+")",", next trigger ",DoubleToString(AimSlip(_Symbol),1)," pips past the aim");
      if(!ok){ g_aimClosing=0; g_aimPx=0.0; WhyDrop(tk); }
     }
  }

//==================================================================
//  SMALL HELPERS
//==================================================================
// ---- Distance unit (v8.0) ----
// Is this symbol forex-like? Deliberately generous: anything that answers yes keeps the EA's original
// pip maths, so no forex or metals user sees a change. Only symbols that are clearly NOT forex
// (indices, futures, stocks, crypto) move to points under Auto.
bool IsCcyCode(string c)
  {
   string L="USD EUR GBP JPY CHF AUD NZD CAD SEK NOK DKK PLN HUF CZK TRY ZAR MXN SGD HKD CNH CNY RUB ILS THB XAU XAG XPT XPD";
   return (StringLen(c)==3 && StringFind(L,c)>=0);
  }
bool SymbolIsForexLike(string sym)
  {
   long cm=SymbolInfoInteger(sym,SYMBOL_TRADE_CALC_MODE);
   if(cm==SYMBOL_CALC_MODE_FOREX || cm==SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE) return true;
   int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   if(dg==3 || dg==5) return true;
   string u=sym; StringToUpper(u);
   if(StringLen(u)>=6 && IsCcyCode(StringSubstr(u,0,3)) && IsCcyCode(StringSubstr(u,3,3))) return true;
   return false;
  }
// The unit for a symbol - decided automatically, never a setting: pips on anything forex-like,
// points (1.00 of price) on indices, futures, stocks and crypto.
int DistUnitFor(string sym)
  {
   return SymbolIsForexLike(sym) ? DU_PIPS : DU_POINTS;
  }
// Price size of ONE unit of a given kind on a symbol.
double UnitSizeOf(string sym,int u)
  {
   int    dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT);
   if(u==DU_POINTS) return 1.0;
   if(u==DU_TICKS)
     {
      double ts=SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_SIZE);
      return (ts>0) ? ts : pt;
     }
   return (dg==3 || dg==5) ? pt*10.0 : pt;   // pips - the original rule
  }
// Price size of ONE unit on a symbol, in the unit currently in force.
double DistUnitSize(string sym){ return UnitSizeOf(sym,DistUnitFor(sym)); }
// ---- What the unit is CALLED (v8.93) ----
// A metal priced like a currency pair (XAUUSD, XAGUSD ...) keeps the pip MATHS above, but nobody calls a cent of gold
// a pip. Where its unit IS the symbol's own point - a 2-decimal gold quote such as 4195.09 - the panel, the SL line
// and the settings sent to the app call it points (Nestor, 11 Oct 2026: "the panel should identify what asset the user
// trades and adapt the labels"). On a 3-decimal gold feed the unit is 10 points, so it stays "pips" there.
// WORDS ONLY: unit sizes, saved settings and every trade's dist_unit are exactly what they were.
bool SymbolIsMetal(string sym)
  {
   string u=sym; StringToUpper(u);
   return (StringFind(u,"XAU")>=0 || StringFind(u,"XAG")>=0 || StringFind(u,"XPT")>=0 || StringFind(u,"XPD")>=0);
  }
bool UnitReadsAsPoints(string sym)
  {
   int u=DistUnitFor(sym);
   if(u==DU_POINTS) return true;
   if(u!=DU_PIPS || !SymbolIsMetal(sym)) return false;
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT);
   return (pt>0 && MathAbs(UnitSizeOf(sym,DU_PIPS)-pt)<pt*0.5);
  }
string DistUnitKey(string sym){ int u=DistUnitFor(sym); return u==DU_TICKS?"ticks":(UnitReadsAsPoints(sym)?"points":"pips"); }
string UnitLbl()  { int u=DistUnitFor(_Symbol); return u==DU_TICKS?"ticks":(UnitReadsAsPoints(_Symbol)?"pts":"pips"); }
string UnitBtn()  { int u=DistUnitFor(_Symbol); return u==DU_TICKS?"TICKS":(UnitReadsAsPoints(_Symbol)?"PTS":"PIPS"); }
double PipSize() { return DistUnitSize(_Symbol); }
// v9.06 (Nestor, 19 Oct 2026: "these are meant to appear a little beyond the TP line so they dont get triggered by accident"): the gap
// between the TP and each trailing / partial step parked beyond it - 5 units, or half the stop when that is more. 5 units is 5 pips
// on EURUSD (unchanged) but only 0.05 on gold counted in points, which stacked every step on the TP line. riskPx: the stop's distance.
double StepGap(double riskPx){ double g=5.0*g_pip; if(riskPx*0.5>g) g=riskPx*0.5; return g; }
// What ONE unit is worth on this chart, for the tooltips of the stop labels and the unit buttons (v8.93):
// "1 pt = 0.01 of price on XAUUSD". A point of gold, of an index and of bitcoin are different sizes, and so are a
// pip of EURUSD and of USDJPY - the word alone never says which.
string UnitTip()
  {
   string l=UnitLbl();
   string one=(l=="pts")?"pt":((l=="ticks")?"tick":"pip");
   return "1 "+one+" = "+DoubleToString(PipSize(),g_digits)+" of price on "+_Symbol;
  }
int    _s(int v){ return (int)MathRound(v*g_ui); }   // scale a design pixel by the UI factor
int VolumeDigits(double step){ int d=0; double s=step; while(s<1.0 && d<8){s*=10.0;d++;} return d; }

double NormalizeVolume(double v)
  {
   if(g_volStep<=0) return 0.0;
   v=MathFloor(v/g_volStep)*g_volStep;
   if(v<g_volMin) v=g_volMin;
   if(v>g_volMax) v=g_volMax;
   return NormalizeDouble(v,g_volDigits);
  }
double CurrentBalance()
  {
   if(InpOverrideBal && InpCustomBalance>0) return InpCustomBalance;
   return AccountInfoDouble(ACCOUNT_BALANCE);
  }
string Fmt(double v,int d){ return DoubleToString(v,d); }

double RiskValGet(){ return g_riskMode==RISK_PERCENT?g_riskPercent:(g_riskMode==RISK_AMOUNT?g_riskAmount:g_fixedLot); }
void   RiskValSet(double v){ if(g_riskMode==RISK_PERCENT)g_riskPercent=v; else if(g_riskMode==RISK_AMOUNT)g_riskAmount=v; else g_fixedLot=v; }
string CurSymbol()
  {
   string c=AccountInfoString(ACCOUNT_CURRENCY);
   if(c=="USD"||c=="AUD"||c=="CAD"||c=="NZD"||c=="SGD"||c=="HKD") return "$";
   if(c=="GBP") return "£";
   if(c=="EUR") return "€";
   if(c=="JPY") return "¥";
   return c;   // fall back to the 3-letter code (e.g. CHF)
  }
string RiskModeText(){ return g_riskMode==RISK_PERCENT?"RISK %":(g_riskMode==RISK_AMOUNT?("RISK "+CurSymbol()):"RISK LOT"); }
string OrderKindText(){ return g_orderKind==OK_MARKET?"MARKET":(g_orderKind==OK_LIMIT?"LIMIT":"STOP"); }

double CalcLot(double slPips,double &riskMoneyOut)
  {
   riskMoneyOut=0.0;
   if(g_riskMode==RISK_FIXED_LOT)
     {
      double lots=NormalizeVolume(g_fixedLot);
      double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
      double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if(ts>0) riskMoneyOut=(slPips*g_pip/ts)*tv*lots;
      return lots;
     }
   double bal=CurrentBalance();
   double riskMoney=(g_riskMode==RISK_PERCENT)? bal*g_riskPercent/100.0 : g_riskAmount;
   riskMoneyOut=riskMoney;
   double tickVal =SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tickSize<=0||tickVal<=0) return 0.0;
   double lossPerLot=(slPips*g_pip/tickSize)*tickVal;
   if(lossPerLot<=0) return 0.0;
   return NormalizeVolume(riskMoney/lossPerLot);
  }
void Warn(string m){ Print("WARNING: ",m); }

void DeleteByPrefix(string pfx)
  {
   for(int i=ObjectsTotal(0,-1,-1)-1;i>=0;i--)
     {
      string nm=ObjectName(0,i,-1,-1);
      if(StringFind(nm,pfx)==0) ObjectDelete(0,nm);
     }
  }

//==================================================================
//  PIXEL <-> PRICE
//==================================================================
double YToPrice(int x,int y)
  {
   int sub=0; datetime t=0; double price=0;
   if(ChartXYToTimePrice(0,x,y,sub,t,price)) return price;
   return 0.0;
  }
int PriceToY(double price)
  {
   // Map price -> pixel using the visible price range (no time/x dependency, so it never
   // intermittently fails the way ChartTimePriceToXY does as the chart scrolls).
   double pmax=ChartGetDouble(0,CHART_PRICE_MAX,0);
   double pmin=ChartGetDouble(0,CHART_PRICE_MIN,0);
   long   h   =ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
   if(pmax<=pmin || h<=0) return -1;
   double frac=(pmax-price)/(pmax-pmin);
   return (int)MathRound(frac*(double)h);
  }

//==================================================================
//  CHART LINES
//==================================================================
void EnsureHLine(string name,double price,color clr,int style,bool selectable)
  {
   if(ObjectFind(0,name)<0)
     {
      ObjectCreate(0,name,OBJ_HLINE,0,0,price);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,false);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,selectable);
      ObjectSetInteger(0,name,OBJPROP_SELECTED,selectable);  // pre-selected => single-drag, no click first
      ObjectSetString (0,name,OBJPROP_TOOLTIP,"\n");          // suppress the default object-name tooltip
      // A NEW line goes to the end of the object list, which is what draws it over the panel.
      // Only here, in the creation branch - the per-tick calls below just update a line that is
      // already in place and must not cost a panel rebuild.
      g_panelRelayer=true;
     }
   ObjectSetDouble (0,name,OBJPROP_PRICE,price);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_STYLE,style);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,1);
   // Foreground layer: the EA's SL/TP/BE/entry lines must sit IN FRONT of MT5's own native
   // position SL/TP lines (and the candles), so keep BACK=false. Native trade-level lines are
   // drawn in the chart layer, below every graphical object, so any foreground object beats
   // them. ZORDER 0 on the lines (set every call) undoes any BACK/ZORDER left over from an
   // older build on the same chart.
   //
   // The panel is NOT held above these lines by its higher OBJPROP_ZORDER, whatever this comment
   // used to claim. The MQL5 reference defines that property as the priority for receiving
   // CHARTEVENT_CLICK and nothing more. Drawing order among foreground objects follows the object
   // list, so a line created after the panel's last rebuild draws over it - which is why a
   // trailing step, the one line you add FROM the panel, was the one crossing it. g_panelRelayer
   // above is what actually keeps the panel on top.
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_ZORDER,0);
  }
double LinePrice(string name){ return ObjectFind(0,name)<0 ? 0.0 : ObjectGetDouble(0,name,OBJPROP_PRICE); }

// Label pinned to the far right of the chart, vertically tracking a price level.
void SetLineText(string name,double price,string txt,color clr)
  {
   if(price<=0) return;
   long ch=ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
   double pmax=ChartGetDouble(0,CHART_PRICE_MAX,0);
   double pmin=ChartGetDouble(0,CHART_PRICE_MIN,0);

   if(ObjectFind(0,name)<0)
     {
      ObjectCreate(0,name,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_RIGHT_UPPER);
      ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_RIGHT_LOWER);
      ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
      ObjectSetString (0,name,OBJPROP_FONT,"Arial");
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_BACK,false);
      ObjectSetInteger(0,name,OBJPROP_XDISTANCE,_s(58));
     }
   if(pmax>pmin && ch>0)
     {
      int yy=(int)MathRound((pmax-price)/(pmax-pmin)*(double)ch);
      if(yy<2) yy=2;
      if(yy>(int)ch-2) yy=(int)ch-2;
      ObjectSetInteger(0,name,OBJPROP_YDISTANCE,yy-1);
     }
   ObjectSetInteger(0,name,OBJPROP_TIMEFRAMES,OBJ_ALL_PERIODS);
   ObjectSetString (0,name,OBJPROP_TEXT,txt);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   DeclutterLabels();
  }

// Line labels all sit at the same spot on the right, just above their line. Two lines at almost the
// same price - a stop moved to break-even, right on the entry - printed "SL" and "Entry" on top of
// each other. So after any label moves: walk them top to bottom, and slide any label that would
// collide with one above it LEFT along its own line (its height never changes, so it still reads as
// that line's label). When the lines separate again, every label returns to its home spot.
void DeclutterLabels()
  {
   string nm[16]; int yv[16]; int wv[16]; int n=0;
   string all[13];
   all[0]=TX_SL; all[1]=TX_EF; all[2]=TX_ENTRY; all[3]=TX_BE; all[4]=TX_TP;
   for(int k=0;k<TS_MAX;k++) all[5+k]=TX_TS+IntegerToString(k);
   for(int k=0;k<PC_MAX;k++) all[9+k]=TX_PC+IntegerToString(k);   // v8.87 partial-close labels
   TextSetFont("Arial",-80);
   for(int k=0;k<13 && n<16;k++)
     {
      if(ObjectFind(0,all[k])<0) continue;
      string t=ObjectGetString(0,all[k],OBJPROP_TEXT);
      if(StringLen(t)==0) continue;
      uint w=0,h=0; TextGetSize(t,w,h);
      nm[n]=all[k]; yv[n]=(int)ObjectGetInteger(0,all[k],OBJPROP_YDISTANCE); wv[n]=(int)MathRound(w*g_ui); n++;
     }
   // top to bottom (insertion sort - a handful of labels)
   for(int i=1;i<n;i++)
     {
      int j=i; while(j>0 && yv[j-1]>yv[j])
        {
         string ts=nm[j]; nm[j]=nm[j-1]; nm[j-1]=ts;
         int ty=yv[j]; yv[j]=yv[j-1]; yv[j-1]=ty;
         int tw=wv[j]; wv[j]=wv[j-1]; wv[j-1]=tw;
         j--;
        }
     }
   int base=_s(58), gap=_s(10), rowH=_s(13);
   int xv[16];
   for(int i=0;i<n;i++)
     {
      int x=base;
      bool moved=true;
      for(int pass=0;pass<n && moved;pass++)   // repeat: a push can land on a label already checked
        {
         moved=false;
         for(int j=0;j<i;j++)
            if(MathAbs(yv[i]-yv[j])<rowH && x<xv[j]+wv[j]+gap && x+wv[i]+gap>xv[j]){ x=xv[j]+wv[j]+gap; moved=true; }
        }
      xv[i]=x;
      if((int)ObjectGetInteger(0,nm[i],OBJPROP_XDISTANCE)!=x) ObjectSetInteger(0,nm[i],OBJPROP_XDISTANCE,x);
     }
  }

// Resolve entry & direction from current lines (no SL clamp). Returns false if invalid.
bool GetEntryDir(int &dir,double &entry,double &slPrice,double &slDist)
  {
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double mid=(ask+bid)/2.0;
   slPrice=LinePrice(LN_SL);
   if(slPrice<=0) return false;
   if(g_orderKind==OK_MARKET)
     {
      dir=(slPrice<mid)?+1:-1;
      entry=(dir>0)?ask:bid;
     }
   else
     {
      entry=LinePrice(LN_ENTRY);
      if(entry<=0) return false;
      dir=(slPrice<entry)?+1:-1;
     }
   slDist=MathAbs(entry-slPrice);
   return (slDist>0);
  }

// Bottom-left hint. Not armed: how to enter exec mode. Armed: how to place a trade.
// A message for the trader, shown for 6 seconds in amber where the execution hint sits (bottom-left).
// It used to go out through Comment(), which MT5 draws in the chart's top-left corner - under the panel,
// so only its tail showed - and it stayed until execution mode next changed.
string g_flashMsg="";
ulong  g_flashUntil=0;
// v9.08: this account's EA running on MetaQuotes' VPS makes this copy stand aside (AsideTick, before OnInit)
bool   g_onVps=false;          // this terminal is the MT5 VPS (TERMINAL_VPS)
bool   g_inCloud=false;        // v9.11: this terminal is Session Terminal's own server (its MT5 lives in C:\ST\<login>)
bool   g_aside=false;          // the VPS copy of this account is running: this copy does nothing
bool   g_vpsHold=false;        // the first ask failed and this account had a VPS copy today: aside until an answer comes
uint   g_vpsT0=0;              // v9.09: when this copy started (GetTickCount): it asks every minute for its first 15 minutes
string VpsKey(string f);       // v9.10: below, with AsideTick (the live line's "role" poke uses it)
string AsideMsg(){ return "Your EA runs on your MT5 VPS, so this copy stands aside. Trade from Session Terminal or with MT5's own buttons."; }
void DrawHint();
void LwMsg(string m);                 // v9.06: the message to Session Terminal as well (defined with the live line)
void Flash(string msg)
  {
   g_flashMsg=msg; g_flashUntil=GetTickCount64()+6000;
   DrawHint(); ChartRedraw();
   LwMsg(msg);
  }
// v8.85 (Nestor, 30 Sep: "why is day cut off?", then "i want it in one line"): MT5 cuts a chart label's text at 63
// characters, and ">> Daily limit reached (1 trade). Stays off until your next day." is 65. So a longer message is
// written as pieces of up to 63 characters, broken after a space and laid side by side on ONE line - Consolas is
// monospaced, so each piece starts exactly where the text before it ends.
void HintLines(string lead,string text,color clr)
  {
   string full=lead+text, parts[]; int n=0;
   while(StringLen(full)>0 && n<4)
     {
      string part=full;
      if(StringLen(full)>63)
        {
         int cut=62; while(cut>20 && StringGetCharacter(full,cut)!=' ') cut--;
         if(cut<=20) cut=62;
         part=StringSubstr(full,0,cut+1); full=StringSubstr(full,cut+1);   // the space ends this piece
        }
      else full="";
      ArrayResize(parts,n+1); parts[n]=part; n++;
     }
   uint w10=0,h10=0;
   TextSetFont("Consolas",-90); TextGetSize("0000000000",w10,h10);
   double cw=w10/10.0; int x0=_s(12), before=0;
   for(int i=0;i<4;i++)
     {
      string nm=PFX+"HINT"+((i==0) ? "" : IntegerToString(i+1));
      if(i>=n){ ObjectDelete(0,nm); continue; }
      mkLabelBL(nm,12,12,parts[i],clr,9);
      ObjectSetInteger(0,nm,OBJPROP_XDISTANCE,x0+(int)MathRound(before*cw));
      before+=StringLen(parts[i]);
     }
  }
void DrawHint()
  {
   if(g_flashMsg!="")
     {
      // No ">> " in front since 8.85 (Nestor: "just remove the >>") - the daily-limit message fits one label without it.
      if(GetTickCount64()<g_flashUntil){ HintLines("",g_flashMsg,COL_PANEL_WARN); return; }
      g_flashMsg="";
     }
   if(g_aside){ HintLines("","Your EA is running on your MT5 VPS - this copy stands aside: no trading, nothing sent",COL_PANEL_WARN); return; }   // v9.08
   if(!g_active){ HintLines("","",clrNONE); return; }   // no lines: all three taken away
   string msg = g_execMode
              ? "Left-click mouse to execute a trade"
              : "Press "+g_execKeyChar+" to enter/exit execution mode";
   HintLines("",msg,ChartTextColour());
  }

void ShowExecutionLines()
  {
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double mid=(ask+bid)/2.0;
   if(g_orderKind!=OK_MARKET) EnsureHLine(LN_ENTRY,mid,EntryLineColour(),STYLE_SOLID,true);
   else { ObjectDelete(0,LN_ENTRY); ObjectDelete(0,TX_ENTRY); }
   // SL is NOT selectable: it follows (and is clamped to) the mouse
   g_slSetPips=g_minSL; g_slSetSide=-1;   // default: min distance, below price (buy)
   EnsureHLine(LN_SL,mid-g_minSL*g_pip,COL_LINE_SL,STYLE_SOLID,false);
   DrawHint();
   RedrawTargets();
   ChartRedraw();
  }
// Full teardown of every exec/preview object (used when leaving exec mode without a trade).
void HideExecutionLines()
  {
   DeleteByPrefix(LN_TP);
   ObjectDelete(0,LN_ENTRY); ObjectDelete(0,TX_ENTRY);
   ObjectDelete(0,LN_SL);
   ObjectDelete(0,LN_BE);
   ObjectDelete(0,TX_SL); ObjectDelete(0,TX_TP); ObjectDelete(0,TX_BE);
   DrawHint();                       // revert to the "press key to enter exec mode" hint
   Comment("");
   ChartRedraw();
  }
// Hide EVERY chart line + label this EA drew (master OFF switch). Panel stays.
void HideAllVisuals()
  {
   DeleteByPrefix("MTM_LINE");
   DeleteByPrefix("MTM_TXT");
   Comment("");
   ChartRedraw();
  }
// Clears the entry-setup lines but KEEPS the BE line (so it stays draggable in the live trade).
void ClearEntryLines()
  {
   DeleteByPrefix(LN_TP);
   ObjectDelete(0,LN_ENTRY); ObjectDelete(0,TX_ENTRY);
   ObjectDelete(0,LN_SL);
   ObjectDelete(0,TX_SL); ObjectDelete(0,TX_TP);
   Comment("");
   ChartRedraw();
  }

// Redraw the SL clamp + TP line from current SL/entry, update labels + readout.
// (BE line is NOT shown in preview - it only appears once a trade is placed.)
void RedrawTargets()
  {
   if(!g_execMode) return;
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);

   // Hold the SL at the distance the user set, measured from the live fill price.
   double slPips=g_slSetPips;
   if(slPips<g_minSL) slPips=g_minSL;
   if(slPips>g_maxSL) slPips=g_maxSL;
   int side=g_slSetSide;          // -1 below price (buy), +1 above (sell)
   int dir =-side;                 // trade direction is opposite the SL side
   double entry;
   if(g_orderKind==OK_MARKET) entry=(dir>0)?ask:bid;
   else { entry=LinePrice(LN_ENTRY); if(entry<=0) entry=(ask+bid)/2.0; }
   double slPrice=entry-dir*slPips*g_pip;
   double slDist =slPips*g_pip;
   ObjectSetDouble(0,LN_SL,OBJPROP_PRICE,slPrice);

   // Single TP line (solid, draggable) labelled "TP"
   string nm=LN_TP+"0";
   if(g_tpOn[0])
     {
      double dist;
      if(g_tpMode==TP_BY_RR)
         dist=g_tpVal[0]*slDist;
      else
        {                                          // pips: exact distance from entry (no spread)
         dist=g_tpVal[0]*g_pip;
        }
      double tpPrice=entry+dir*dist;
      EnsureHLine(nm,tpPrice,COL_LINE_TP,STYLE_SOLID,true);
      SetLineText(TX_TP,tpPrice,"TP",COL_LINE_TP);
     }
   else { ObjectDelete(0,nm); ObjectDelete(0,TX_TP); }
   for(int i=1;i<6;i++) ObjectDelete(0,LN_TP+IntegerToString(i));

   // SL label (word + live pips) at far right
   SetLineText(TX_SL,slPrice,StringFormat("SL  %.1f %s",slPips,UnitLbl()),COL_LINE_SL);

   // Pending orders: name the line the SL is measured FROM. Unlabelled and near-invisible, it
   // read as the SL misbehaving around thin air; the 4 pips were always correct - from here.
   if(g_orderKind!=OK_MARKET && ObjectFind(0,LN_ENTRY)>=0)
      SetLineText(TX_ENTRY,LinePrice(LN_ENTRY),"ENTRY  "+OrderKindText()+" (drag)",EntryLineColour());
   else ObjectDelete(0,TX_ENTRY);
  }

// After a drag, convert the new line price back into stored settings.
void RecalcFromDrag(string name)
  {
   int dir; double entry,slPrice,slDist;
   if(!GetEntryDir(dir,entry,slPrice,slDist)) return;
   if(name==LN_BE)
     {
      g_beRR = MathAbs(LinePrice(LN_BE)-entry)/slDist;
      return;
     }
   for(int i=0;i<6;i++)
     {
      if(name==LN_TP+IntegerToString(i))
        {
         double dist=MathAbs(LinePrice(name)-entry);
         g_tpVal[i]=(g_tpMode==TP_BY_RR)? dist/slDist : dist/g_pip;
         return;
        }
     }
   // entry line moved -> nothing to store; RedrawTargets handles it
  }

bool ResolveForOrder(int &dir,double &entry,double &slPrice,double &slPips,string &err)
  {
   double slDist;
   if(!GetEntryDir(dir,entry,slPrice,slDist)){ err="Set the stop-loss first."; return false; }
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   if(g_orderKind==OK_LIMIT)
     {
      if(dir>0 && entry>=ask){ err="Buy Limit must be BELOW price."; return false; }
      if(dir<0 && entry<=bid){ err="Sell Limit must be ABOVE price."; return false; }
     }
   else if(g_orderKind==OK_STOP)
     {
      if(dir>0 && entry<=ask){ err="Buy Stop must be ABOVE price."; return false; }
      if(dir<0 && entry>=bid){ err="Sell Stop must be BELOW price."; return false; }
     }
   slPips=slDist/g_pip;
   double clamp=slPips; if(clamp<g_minSL)clamp=g_minSL; if(clamp>g_maxSL)clamp=g_maxSL;
   if(MathAbs(clamp-slPips)>1e-8)
     {
      slPrice=entry-dir*clamp*g_pip;
      slPips=clamp;
     }
   return true;
  }

//==================================================================
//  TRADING ACTIONS
//==================================================================
// How much of the stop a fill is allowed to slip. Expressed against THIS trade's stop rather
// than as a point count, because a point is a different thing on every instrument - 30 points is
// 3 pips on 5-digit EURUSD, most of a 2-4 pip stop, and a small fraction of a normal stop on a
// gold or index feed. The stop distance is already denominated in the instrument, so using it as
// the yardstick needs no per-symbol configuration and bounds the real harm: with the Max SL
// ceiling in play, an adverse fill can only push the stop this fraction of its width inside the
// structure, on any market.
#define SLIP_PCT_OF_SL 20.0

bool g_sendTried=false;   // v9.02: SendOne was reached (an order from the app tells a refusal by the EA from the broker's)
// v9.17: the send's own result, kept - the fill's re-anchor (a modify) runs straight after and overwrote trade's, so an order from
// the app was acknowledged with ticket 0 and a guessed price whenever MT5 already showed the position inside PlaceTrade
uint g_sendRc=0; ulong g_sendOrder=0; double g_sendPx=0.0, g_sendVol=0.0;
// v9.25: the order from Live Charts being placed (its command's id), and whether it was answered at the fill already (LwAckEarly)
string g_lwOpenCid=""; bool g_lwOpenAcked=false;
void LwAckEarly(int dir);   // defined with the live line's orders (below)
bool SendOneX(int dir,double volume,double entry,double slPrice,double tpPrice);
bool SendOne(int dir,double volume,double entry,double slPrice,double tpPrice)
  {
   g_sendRc=0; g_sendOrder=0; g_sendPx=0.0; g_sendVol=0.0;
   bool r=SendOneX(dir,volume,entry,slPrice,tpPrice);
   if(volume>0){ g_sendRc=trade.ResultRetcode(); g_sendOrder=trade.ResultOrder(); g_sendPx=trade.ResultPrice(); g_sendVol=trade.ResultVolume(); }
   return r;
  }
bool SendOneX(int dir,double volume,double entry,double slPrice,double tpPrice)
  {
   g_sendTried=true;
   if(volume<=0) return false;
   string cm="MTM";
   if(g_orderKind==OK_MARKET)
     {
      // Floored at the live spread: a tolerance below the spread refuses fills for no benefit,
      // and the spread is instrument-relative for free. InpSlippage is only the fallback for a
      // stop distance we somehow do not have - never a ceiling, since capping a proportional
      // value at a fixed point count would put the instrument dependence straight back in.
      double slDistPx=MathAbs(entry-slPrice);
      ulong  devPts  =InpSlippage;
      if(slDistPx>0.0 && g_point>0.0)
        {
         double spreadPx=SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID);
         if(spreadPx<0.0) spreadPx=0.0;
         double tolPx=slDistPx*SLIP_PCT_OF_SL/100.0;
         if(tolPx<spreadPx) tolPx=spreadPx;
         devPts=(ulong)MathMax(1.0,MathRound(tolPx/g_point));
        }
      trade.SetDeviationInPoints(devPts);
      Print("MTM slippage: SL ",DoubleToString(slDistPx/g_pip,1)," pips -> allowing ",
            (int)devPts," points (",DoubleToString(devPts*g_point/g_pip,2)," pips) of slip.");
      return dir>0 ? trade.Buy(volume,_Symbol,0,slPrice,tpPrice,cm)
                   : trade.Sell(volume,_Symbol,0,slPrice,tpPrice,cm);
     }
   if(g_orderKind==OK_LIMIT)
      return dir>0 ? trade.BuyLimit(volume,entry,_Symbol,slPrice,tpPrice,ORDER_TIME_GTC,0,cm)
                   : trade.SellLimit(volume,entry,_Symbol,slPrice,tpPrice,ORDER_TIME_GTC,0,cm);
   return dir>0 ? trade.BuyStop(volume,entry,_Symbol,slPrice,tpPrice,ORDER_TIME_GTC,0,cm)
                : trade.SellStop(volume,entry,_Symbol,slPrice,tpPrice,ORDER_TIME_GTC,0,cm);
  }

// v9.21 (Nestor's 70K, 3 Nov 2026, 08:03 UTC: a 4.0-pip sell filled 0.5 pips better, and the Lead's file, written by another chart, told the copies 4.5 before
// the stop was moved onto the fill: 1.11 lots instead of about 1.25, and sl_pips 4.5 in the record for good). What was asked for, for that chart to read: the order's
// prices and the distances from the fill they stand for. A terminal variable per symbol, the time last; only a market order sets it.
string CpRqKey(string sym,string f){ return "MMC_RQ"+f+"_"+sym; }
void CpRqSet(string sym,double sl,double tp,double slDist,double tpDist)
  {
   GlobalVariableSet(CpRqKey(sym,"S"),sl); GlobalVariableSet(CpRqKey(sym,"T"),tp);
   GlobalVariableSet(CpRqKey(sym,"D"),slDist); GlobalVariableSet(CpRqKey(sym,"P"),tpDist);
   GlobalVariableSet(CpRqKey(sym,"W"),(double)TimeGMT());
  }

//==================================================================
//  DAILY TRADE LIMIT  (timezone-aware; resets at the user's local midnight)
//==================================================================
int      g_tradesToday = 0;
string   g_lastStage   = "init";   // last OnTick stage that COMPLETED - read by the heartbeat
datetime g_dayStartSrv = 0;
long     g_brokerOff   = LONG_MAX;   // server-time minus UTC, in seconds. LONG_MAX = not known yet.

string StateKey(string field);       // defined further down; declared here so the offset helpers can use it
bool AppTradeOn();                    // v9.02: the panel's App trading button (defined further down)
bool g_hiAgain=false;                 // v9.02: App trading switched - the live line says "hi" again

// Measure the broker offset ONLY on a fresh tick. TimeCurrent() is the time of the last
// tick, so between ticks (weekends, holidays, a terminal that just started) it is stale
// and subtracting TimeGMT() from it gives nonsense. Called from OnTick, where a tick has
// by definition just arrived.
void UpdateBrokerOffset()
  {
   static datetime lastSeen = 0;
   datetime tc = TimeCurrent();
   if(tc == lastSeen) return;                       // no new tick: TimeCurrent() cannot be trusted
   lastSeen = tc;
   long off = (long)tc - (long)TimeGMT();
   if(MathAbs((double)off) > 14*3600) return;       // no broker sits more than 14h from UTC
   long q = 15*60;                                  // brokers use whole or half hours; quantise away jitter
   off = (long)(MathRound((double)off/(double)q)*q);
   if(off == g_brokerOff) return;
   g_brokerOff = off;
   GlobalVariableSet(StateKey("brokerOff"), (double)off);
  }

// The last offset we actually trusted. Survives restarts, so a Monday-morning start with
// no ticks yet still knows what day it is.
long BrokerOff()
  {
   if(g_brokerOff != LONG_MAX) return g_brokerOff;
   if(GlobalVariableCheck(StateKey("brokerOff")))
     { g_brokerOff = (long)GlobalVariableGet(StateKey("brokerOff")); return g_brokerOff; }
   // Never measured one: MT5's own running estimate of the server clock, quantised like a measured one. v9.12 (23 Oct
   // 2026): this used TimeCurrent(), the LAST TICK's time - frozen since the close for a terminal started after it - so
   // a cloud MT5 started 12 minutes after Friday's close sent every bar 12 minutes late, and months of 1/2/12/17-minute
   // copies sat beside the real candles in the store.
   long off = (long)TimeTradeServer() - (long)TimeGMT();
   if(MathAbs((double)off) > 14*3600) off = 0;
   long q = 15*60;
   return (long)(MathRound((double)off/(double)q)*q);
  }

// Last Sunday of a month at a given UTC hour (EU/UK DST switch points).
datetime LastSundayOfMonth(int yr,int mon,int hourUTC)
  {
   MqlDateTime t; t.year=yr; t.mon=mon; t.day=31; t.hour=hourUTC; t.min=0; t.sec=0; t.day_of_week=0; t.day_of_year=0;
   datetime dd=StructToTime(t);
   MqlDateTime td; TimeToStruct(dd,td);
   return dd - (datetime)(td.day_of_week*86400);
  }
// Nth Sunday of a month at a given UTC hour (US DST switch points).
datetime NthSundayOfMonth(int yr,int mon,int n,int hourUTC)
  {
   MqlDateTime t; t.year=yr; t.mon=mon; t.day=1; t.hour=hourUTC; t.min=0; t.sec=0; t.day_of_week=0; t.day_of_year=0;
   datetime dd=StructToTime(t);
   MqlDateTime td; TimeToStruct(dd,td);
   int firstSun=(7-td.day_of_week)%7;
   return dd + (datetime)((firstSun+(n-1)*7)*86400);
  }
bool IsEuDST(datetime utc)
  {
   MqlDateTime t; TimeToStruct(utc,t);
   datetime s=LastSundayOfMonth(t.year,3,1);   // last Sun Mar 01:00 UTC
   datetime e=LastSundayOfMonth(t.year,10,1);  // last Sun Oct 01:00 UTC
   return (utc>=s && utc<e);
  }
bool IsUsDST(datetime utc)
  {
   MqlDateTime t; TimeToStruct(utc,t);
   // v8.72: before 2007 the US ran daylight saving from the 1st Sunday of April to the last Sunday
   // of October. Deep history reaches back to 2000, and the modern dates put a few weeks of every
   // spring and autumn from 2000-2006 an hour out (138 daily bars on EURUSD, fixed in the DB).
   if(t.year<2007)
     {
      datetime s0=NthSundayOfMonth(t.year,4,1,7);    // 1st Sun Apr 07:00 UTC (02:00 EST)
      datetime e0=LastSundayOfMonth(t.year,10,6);    // last Sun Oct 06:00 UTC (02:00 EDT)
      return (utc>=s0 && utc<e0);
     }
   datetime s=NthSundayOfMonth(t.year,3,2,7);   // 2nd Sun Mar 07:00 UTC
   datetime e=NthSundayOfMonth(t.year,11,1,6);  // 1st Sun Nov 06:00 UTC
   return (utc>=s && utc<e);
  }
bool IsSouthDST(datetime utc)   // Southern hemisphere (AU/NZ approx): 1st Sun Oct -> 1st Sun Apr
  {
   MqlDateTime t; TimeToStruct(utc,t);
   datetime octStart=NthSundayOfMonth(t.year,10,1,16);  // ~1st Sun Oct (local ~02:00 = ~16:00 UTC)
   datetime aprEnd  =NthSundayOfMonth(t.year,4,1,16);    // ~1st Sun Apr
   return (utc>=octStart || utc<aprEnd);
  }
//==================================================================
//  BROKER CLOCK -> UTC FOR ANY DATE  (v8.7)
//  BrokerOff() is the offset NOW. A bar from last winter was stamped by a server clock an hour
//  different, so converting it with today's offset put it an hour early - and after a clock
//  change the same bar was stored twice, an hour apart. Most brokers run "New York close"
//  servers (GMT+2 winter / GMT+3 summer on US dates); some use EU dates, some never change.
//  BrokerDstDetect() (Trade Replay section) works out which from the broker's own history.
//==================================================================
int g_bdst = -1;   // -1 not known yet, 0 no DST, 1 US dates, 2 EU dates

bool BrokerDstOn(int rule,datetime utc)
  {
   if(rule==1) return IsUsDST(utc);
   if(rule==2) return IsEuDST(utc);
   return false;
  }

// Server-minus-UTC at the moment a SERVER time happened. Today's offset while the rule is not
// known yet - exactly what every version before 8.7 did.
long SrvOffAt(datetime srv)
  {
   long now=BrokerOff();
   if(g_bdst<=0) return now;
   long stdOff=now-(BrokerDstOn(g_bdst,TimeGMT())?3600:0);
   datetime utcGuess=(datetime)((long)srv-stdOff);
   return stdOff+(BrokerDstOn(g_bdst,utcGuess)?3600:0);
  }

// Effective UTC offset for the day-reset boundary = standard offset + DST (in season).
double EffectiveUTCOffset()
  {
   if(InpDstMode==DST_AUTO) return (double)((long)TimeLocal()-(long)TimeGMT())/3600.0;  // this PC clock offset (OS handles DST)
   double dst=0.0;
   if(InpDstMode==DST_EU    && IsEuDST(TimeGMT()))    dst=1.0;
   if(InpDstMode==DST_US    && IsUsDST(TimeGMT()))    dst=1.0;
   if(InpDstMode==DST_SOUTH && IsSouthDST(TimeGMT())) dst=1.0;
   return InpDayResetUTC + dst;
  }

// What the day-reset is actually keyed to, in words. A trader on a VPS in another country
// will otherwise never discover that their "midnight" is somebody else's.
string DayResetLabel()
  {
   double off = EffectiveUTCOffset();
   int    hh  = (int)MathFloor(MathAbs(off));
   int    mm  = (int)MathRound((MathAbs(off)-hh)*60.0);
   string sgn = (off<0) ? "-" : "+";
   string tz  = "UTC" + ((MathAbs(off)<0.01) ? "" : sgn+IntegerToString(hh)+(mm>0 ? ":"+StringFormat("%02d",mm) : ""));
   return "Resets 00:00 " + tz;
  }

int UserDayIndex()
  {
   int      offSec  = (int)MathRound(EffectiveUTCOffset()*3600.0);
   long     userNow = (long)TimeGMT() + offSec;
   return (int)(userNow / 86400);          // days since epoch, in the trader's own timezone
  }

datetime UserDayStartServer()
  {
   datetime nowUTC   = TimeGMT();                            // always advances, ticks or not
   int      offSec   = (int)MathRound(EffectiveUTCOffset()*3600.0);
   datetime userNow  = nowUTC + offSec;
   datetime userMid  = userNow - (userNow % 86400);          // local midnight (shifted)
   datetime startUTC = userMid - offSec;                     // back to UTC
   return (datetime)((long)startUTC + BrokerOff());          // trusted offset, NOT TimeCurrent()
  }

// v8.94: the daily limit is PER SYMBOL (Nestor, 11 Oct 2026: EURUSD at 1 and XAUUSD at 1 = one of each a day; a
// EURUSD trade must not use up gold's). Each chart counts today's entries in its own symbol against its own Max
// trades; until 8.93 every chart counted every entry on the account. sym "" still counts them all.
int CountTradesSince(datetime dayStart,string sym="")
  {
   // End bound from TimeGMT() too - TimeCurrent()+3600 is stale over a weekend, and an end
   // that lands BEFORE dayStart makes HistorySelect return an empty set at random.
   datetime endSrv = (datetime)((long)TimeGMT() + BrokerOff() + 3600);
   if(!HistorySelect(dayStart, endSrv)) return 0;
   int cnt=0, total=HistoryDealsTotal();
   for(int i=0;i<total;i++)
     {
      ulong tk=HistoryDealGetTicket(i);
      if(tk==0) continue;
      if((long)HistoryDealGetInteger(tk,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
      long dt=(long)HistoryDealGetInteger(tk,DEAL_TYPE);
      if(dt!=DEAL_TYPE_BUY && dt!=DEAL_TYPE_SELL) continue;
      if(sym!="" && HistoryDealGetString(tk,DEAL_SYMBOL)!=sym) continue;
      cnt++;
     }
   return cnt;
  }

// v9.28 (Nestor, 29 Dec 2026: "i already set my max trades per day in settings accounts, why did i have to change it here"): the account's
// Max trades per day, set once in Session Terminal ("dn"), counts every symbol together and stops new entries by itself (RuleRefuse). While
// it is there this chart's own Max trades box is not used; without it the box works as it always did.
int  DayCapSym(){ return (g_ruDayTrades>0) ? 0 : g_maxTradesDay; }
void RefreshDayCount()
  {
   g_dayStartSrv = UserDayStartServer();
   g_tradesToday = CountTradesSince(g_dayStartSrv,_Symbol);   // this chart's symbol only (8.94)
  }

bool DayLimitReached()
  {
   if(DayCapSym()<=0) return false;
   if(UserDayStartServer()!=g_dayStartSrv) RefreshDayCount();
   return (g_tradesToday>=g_maxTradesDay);
  }

//==================================================================
//  v9.15 ORDER RULES (Nestor, 24 Oct 2026: "the daily loss hit you cant lift it ... block myself for the next 4 hours and it
//  unlocks for the NY session again"). Session Terminal sends this account's rules ("rules", signed with the sync token) and this
//  EA refuses an order that breaks one, saying why ("rule:kind:until:extra" in its answer, plain words on the chart).
//  - Locks stop every new entry until they end, and nothing here lifts them early - a later win neither: the daily loss
//    (until the next day), a session's loss or number of trades (until the next session opens - Asia, London, New York, at the
//    Session Indicator's times in London time), and a break the member took (1 h / 2 h / 4 h / the next session / tomorrow).
//  - The others refuse only that order: the time between entries, the money at risk across open trades, the allowed symbols.
//  - Closing and managing an open trade is never blocked.
//  - While locked, a trade opened anywhere else (MT5's phone app) is closed at once, and the orders still waiting are cancelled
//    when the lock starts - with "close trades opened elsewhere" on (each account's switch, on unless switched off; Nestor said
//    yes to that, 24 Oct 2026).
//  - Making a rule looser reaches this EA only from the next trading day (the app keeps the stricter one until then).
//  Every chart of the account shares one copy of the rules: a file in this terminal's MQL5\Files, read every 2 seconds.
//==================================================================
string g_ruRaw="";            // the rules as the app sent them ("k=v;k=v"); "" = none
uint   g_ruFileChk=0;
// v9.24 (Nestor, 5 Nov 2026: "yes put it in the enxt update"): a daily limit some firms measure from the day's high, not its start (TTT's 1-Step).
// "dlh" in the app's rules: how far the day's result, open trades included, may fall from its highest point. No firm's name here: no "dlh", nothing changes.
double g_ruDayFromHi=0, g_ruDayHi=0; uint g_ruHiFlushMs=0;
double g_ruDayLoss=0, g_ruSesLoss=0, g_ruSesLossR=0, g_ruOpenRisk=0, g_ruOpenRiskR=0;
int    g_ruSesTrades=0, g_ruGapMin=0, g_ruLonOff=0;
int    g_ruDayCnt=0, g_ruDayCntWas=-1, g_ruDayCapWas=-1; long g_ruDayUntil=0;   // v9.28: entries today on the account, and when its next day starts (UTC)
string g_ruSyms="";           // "/EURUSD/XAUUSD/" - "" = any symbol
bool   g_ruCloseElse=true;
long   g_ruBreakUntil=0, g_ruBreakSet=0;   // UTC
int    g_ruOpen[3]={0,480,780};            // Asia, London, New York open: minutes after London midnight
bool   g_ruHasSes=false;
// the account's day for the daily loss (24 Oct 2026): "dz" - minutes the reset's time zone is ahead of UTC now (FTMO: midnight in
// Prague; a personal account: midnight in London; the app sends it again when the clocks change), "srv" - the broker server's
// midnight (another prop firm), none - this EA's own day (as its daily trade limit)
int    g_ruDz=0; bool g_ruHasDz=false, g_ruDzSrv=false;
string g_ruDzName="";   // "lon" / "prg": London's or Prague's midnight, worked out here with the EU clock change (the app's minutes were an hour out the night the clocks changed, 25 Oct 2026)
// London's and Prague's offsets from UTC at a moment (the EU rule: summer time from the last Sunday of March to the last of October, 01:00 UTC)
int RuLonOff(long utc){ return IsEuDST((datetime)utc) ? 60 : 0; }
int RuZoneOff(long utc){ if(g_ruDzName=="lon") return RuLonOff(utc); if(g_ruDzName=="prg") return IsEuDST((datetime)utc) ? 120 : 60; return g_ruDz; }
// a zone's midnight that starts the day holding utc, and the next one - each with the zone's offset at that midnight
long RuZoneDayStart(long utc)
  {
   long o=RuZoneOff(utc), loc=utc+o*60, mid=loc-(loc%86400), t=mid-o*60, o2=RuZoneOff(t);
   if(o2!=o){ long t2=mid-o2*60; if(RuZoneOff(t2)==o2 && t2<=utc) t=t2; }
   return t;
  }
// worked out once a second (RulesEval): the lock in force (0 none, 1 the day, 2 the session, 3 a break), until and since (UTC)
int    g_ruLk=0, g_ruLkWas=0; long g_ruLkUntil=0, g_ruLkStart=0;
long   g_ruLkStartK[4]={0,0,0,0}, g_ruLkUntilK[4]={0,0,0,0};
double g_ruDpl=0, g_ruSpl=0, g_ruOrk=0; int g_ruSn=0, g_ruSeg=-1, g_ruSegN=-1;
long   g_ruLastEntry=0, g_ruNextDay=0, g_ruSegNext=0;
string g_ruCode="";           // why the last order was refused, for the app's answer
uint   g_ruEvalMs=0;
ulong  g_ruTriedTk[]; long g_ruTriedAt[];   // trades already asked to close while locked, and when

string RuFile(){ return "st_rules_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+".txt"; }
string RuKey(string f){ return "STRU_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+f; }
string RuSymKey(string s)
  {
   string u=s; StringToUpper(u); string o="";
   for(int i=0;i<StringLen(u);i++){ ushort c=StringGetCharacter(u,i); if((c>='A' && c<='Z') || (c>='0' && c<='9')) o+=ShortToString(c); }
   return o;
  }
int RuHHMM(string v,int def)
  {
   int c=StringFind(v,":"); if(c<=0) return def;
   int h=(int)StringToInteger(StringSubstr(v,0,c)), m=(int)StringToInteger(StringSubstr(v,c+1));
   if(h<0 || h>23 || m<0 || m>59) return def;
   return h*60+m;
  }
string RuSesName(int j){ return (j==0) ? "Asia" : ((j==1) ? "London" : ((j==2) ? "New York" : "the next session")); }
void RulesParse(string raw)
  {
   g_ruRaw=raw; g_ruDayFromHi=0; g_ruDayLoss=0; g_ruSesLoss=0; g_ruSesLossR=0; g_ruOpenRisk=0; g_ruOpenRiskR=0; g_ruSesTrades=0; g_ruGapMin=0; g_ruDayTrades=0;
   g_ruSyms=""; g_ruCloseElse=true; g_ruBreakUntil=0; g_ruBreakSet=0; g_ruLonOff=0; g_ruHasSes=false; g_ruDz=0; g_ruHasDz=false; g_ruDzSrv=false; g_ruDzName="";
   g_ruOpen[0]=0; g_ruOpen[1]=480; g_ruOpen[2]=780;
   string kv[]; int n=StringSplit(raw,';',kv);
   for(int i=0;i<n;i++)
     {
      int e=StringFind(kv[i],"="); if(e<=0) continue;
      string k=StringSubstr(kv[i],0,e), v=StringSubstr(kv[i],e+1); double d=StringToDouble(v);
      if(k=="dl") g_ruDayLoss=MathMax(0.0,d);
      else if(k=="dlh") g_ruDayFromHi=MathMax(0.0,d);
      else if(k=="sl") g_ruSesLoss=MathMax(0.0,d);
      else if(k=="slr") g_ruSesLossR=MathMax(0.0,d);
      else if(k=="dn") g_ruDayTrades=(int)MathMax(0.0,d);
      else if(k=="sn") g_ruSesTrades=(int)MathMax(0.0,d);
      else if(k=="gp") g_ruGapMin=(int)MathMax(0.0,d);
      else if(k=="or") g_ruOpenRisk=MathMax(0.0,d);
      else if(k=="orr") g_ruOpenRiskR=MathMax(0.0,d);
      else if(k=="sy")
        {
         string a[]; int m=StringSplit(v,'/',a); string s="/";
         for(int j=0;j<m;j++){ string x=RuSymKey(a[j]); if(StringLen(x)>0) s+=x+"/"; }
         g_ruSyms=(StringLen(s)>1) ? s : "";
        }
      else if(k=="ce") g_ruCloseElse=(d!=0);
      else if(k=="bk") g_ruBreakUntil=(long)StringToInteger(v);
      else if(k=="bs") g_ruBreakSet=(long)StringToInteger(v);
      else if(k=="lo") g_ruLonOff=(int)StringToInteger(v);
      else if(k=="dz"){ if(v=="srv") g_ruDzSrv=true; else if(v=="lon" || v=="prg"){ g_ruDzName=v; g_ruHasDz=true; } else { g_ruDz=(int)StringToInteger(v); g_ruHasDz=true; } }
      else if(k=="so")
        {
         string a[]; int m=StringSplit(v,'/',a);
         if(m==3){ for(int j=0;j<3;j++) g_ruOpen[j]=RuHHMM(a[j],g_ruOpen[j]); g_ruHasSes=true; }
        }
     }
  }
void RulesSave(string raw)
  {
   int h=FileOpen(RuFile(),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_SHARE_READ);
   if(h==INVALID_HANDLE){ Print("Session Terminal rules: could not write ",RuFile()," (",GetLastError(),")"); return; }
   FileWriteString(h,raw); FileClose(h);
  }
// the account's rules as another chart of it saved them (every 2 s)
void RulesLoad(bool force)
  {
   uint now=GetTickCount(); if(!force && g_ruFileChk!=0 && now-g_ruFileChk<2000) return; g_ruFileChk=now;
   string raw="";
   if(FileIsExist(RuFile()))
     {
      int h=FileOpen(RuFile(),FILE_READ|FILE_TXT|FILE_ANSI|FILE_SHARE_READ|FILE_SHARE_WRITE);
      if(h==INVALID_HANDLE) return;                 // being written: next time
      while(!FileIsEnding(h)) raw+=FileReadString(h);
      FileClose(h);
      StringTrimLeft(raw); StringTrimRight(raw);
     }
   if(raw!=g_ruRaw){ RulesParse(raw); g_ruEvalMs=0; }   // the app hears it with the next "set"
  }
// one R in money: this chart's risk setting (none on fixed lots)
double RuOneR(){ return (g_riskMode==RISK_PERCENT) ? CurrentBalance()*g_riskPercent/100.0 : ((g_riskMode==RISK_AMOUNT) ? g_riskAmount : 0.0); }
double RuSesLossMoney(){ if(g_ruSesLoss>0) return g_ruSesLoss; double r=RuOneR(); return (g_ruSesLossR>0 && r>0) ? g_ruSesLossR*r : 0.0; }
double RuOpenRiskMoney(){ if(g_ruOpenRisk>0) return g_ruOpenRisk; double r=RuOneR(); return (g_ruOpenRiskR>0 && r>0) ? g_ruOpenRiskR*r : 0.0; }
// the money a position still risks to its stop (none past break-even, none without a stop)
double RuPosRisk(ulong tk)
  {
   if(!PositionSelectByTicket(tk)) return 0.0;
   string s=PositionGetString(POSITION_SYMBOL);
   double op=PositionGetDouble(POSITION_PRICE_OPEN), sl=PositionGetDouble(POSITION_SL), vol=PositionGetDouble(POSITION_VOLUME);
   if(sl<=0) return 0.0;
   double dist=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? (op-sl) : (sl-op);
   if(dist<=0) return 0.0;
   double tv=SymbolInfoDouble(s,SYMBOL_TRADE_TICK_VALUE_LOSS), ts=SymbolInfoDouble(s,SYMBOL_TRADE_TICK_SIZE);
   if(tv<=0) tv=SymbolInfoDouble(s,SYMBOL_TRADE_TICK_VALUE);
   if(tv<=0 || ts<=0) return 0.0;
   return dist/ts*tv*vol;
  }
void RulesEval(bool force)
  {
   uint nowMs=GetTickCount();
   if(!force && g_ruEvalMs!=0 && nowMs-g_ruEvalMs<1000) return;
   g_ruEvalMs=nowMs;
   g_ruLk=0; g_ruLkUntil=0; g_ruLkStart=0;
   if(StringLen(g_ruRaw)==0){ g_ruDayCnt=0; g_ruDayUntil=0; g_ruDpl=0; g_ruSpl=0; g_ruSn=0; g_ruOrk=0; g_ruLastEntry=0; g_ruSeg=-1; g_ruSegN=-1; g_ruSegNext=0; return; }
   long off=BrokerOff(), nowUtc=(long)TimeGMT(), dayUtc;
   if(g_ruDzSrv){ long srv=nowUtc+off; dayUtc=srv-(srv%86400)-off; }                                         // the server's midnight
   else if(g_ruHasDz) dayUtc=RuZoneDayStart(nowUtc);                                                      // midnight where the account's day resets
   else dayUtc=(long)UserDayStartServer()-off;                                                               // this EA's own day
   datetime dayStart=(datetime)(dayUtc+off);                                                                 // server time, for the history
   g_ruNextDay=g_ruHasDz ? RuZoneDayStart(dayUtc+86400+7200) : dayUtc+86400;                                 // the next one (a 23 or 25 hour day when the clocks change)
   if(g_ruDzSrv){ long sm=(long)dayStart+86400; g_ruNextDay=sm-SrvOffAt((datetime)sm); }                      // the server's next midnight, with its own clock change
   // the session now and the next one, from the opens in London time
   long segStart=0, segNext=0; g_ruSeg=-1; g_ruSegN=-1;
   if(g_ruHasSes)
     {
      long lo=RuLonOff(nowUtc), lon=nowUtc+lo*60, mid=lon-(lon%86400), best=-1, nb=-1;
      for(int d=-1;d<=1;d++) for(int j=0;j<3;j++)
        {
         long tl=mid+(long)d*86400+(long)g_ruOpen[j]*60, t=tl-(long)RuLonOff(tl-lo*60)*60;   // that open in UTC, with London's offset then
         if(t<=nowUtc && (best<0 || t>best)){ best=t; g_ruSeg=j; }
         if(t>nowUtc && (nb<0 || t<nb)){ nb=t; g_ruSegN=j; }
        }
      if(best>=0) segStart=best;
      if(nb>=0) segNext=nb;
     }
   g_ruSegNext=segNext;
   // today's and this session's closed results and entries, and the last entry
   long fromSrv=(long)dayStart;
   if(segStart>0 && segStart+off<fromSrv) fromSrv=segStart+off;
   if(nowUtc+off-86400<fromSrv) fromSrv=nowUtc+off-86400;
   long tradeDay=(long)UserDayStartServer(); g_ruDayUntil=tradeDay-off+86400;    // v9.28: the trades' day is the one the Max trades box always used
   if(tradeDay<fromSrv) fromSrv=tradeDay;
   ulong ords[]; int dn=0;
   double dpl=0, spl=0; int sn=0; long lastIn=0, lastDeal=0;
   if(HistorySelect((datetime)fromSrv,(datetime)(nowUtc+off+3600)))
     {
      int tot=HistoryDealsTotal();
      for(int i=0;i<tot;i++)
        {
         ulong tk=HistoryDealGetTicket(i); if(tk==0) continue;
         long dt=HistoryDealGetInteger(tk,DEAL_TYPE); if(dt!=DEAL_TYPE_BUY && dt!=DEAL_TYPE_SELL) continue;
         long tsrv=(long)HistoryDealGetInteger(tk,DEAL_TIME), tutc=tsrv-SrvOffAt((datetime)tsrv);
         double net=HistoryDealGetDouble(tk,DEAL_PROFIT)+HistoryDealGetDouble(tk,DEAL_SWAP)+HistoryDealGetDouble(tk,DEAL_COMMISSION)+HistoryDealGetDouble(tk,DEAL_FEE);
         bool isIn=(HistoryDealGetInteger(tk,DEAL_ENTRY)==DEAL_ENTRY_IN);
         if(tutc>lastDeal) lastDeal=tutc;
         if(tsrv>=(long)dayStart) dpl+=net;
         if(segStart>0 && tutc>=segStart){ spl+=net; if(isIn) sn++; }
         if(isIn && tutc>lastIn) lastIn=tutc;
         if(isIn && tsrv>=tradeDay)                                               // v9.28: one order filled in parts is one trade
           {
            ulong o=(ulong)HistoryDealGetInteger(tk,DEAL_ORDER); bool had=false;
            for(int j=0;j<dn && !had;j++) if(o>0 && ords[j]==o) had=true;
            if(!had){ ArrayResize(ords,dn+1,32); ords[dn++]=o; }
           }
        }
     }
   g_ruDpl=dpl; g_ruSpl=spl; g_ruSn=sn; g_ruLastEntry=lastIn; g_ruDayCnt=dn;
   double ork=0, flt=0; for(int i=PositionsTotal()-1;i>=0;i--){ ulong p=PositionGetTicket(i); if(p>0){ ork+=RuPosRisk(p); flt+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP); } }
   g_ruOrk=ork;
   // v9.24: the day's high, as the day's result with open trades (so a deposit or a payout doesn't move it). Kept in a GlobalVariable: every chart shares it and a restart
   // can't hand back room the firm doesn't allow. A new day starts it again; first seen after trades already closed today (the EA was off at the reset), it is at least the day's start
   bool overHi=false; g_ruDayHi=0;
   if(g_ruDayFromHi>0)
     {
      double m=dpl+flt; string kD=RuKey("dhd"), kH=RuKey("dhv");
      bool sameDay=(GlobalVariableCheck(kD) && GlobalVariableCheck(kH) && (long)GlobalVariableGet(kD)==(long)dayStart);
      double was=sameDay ? GlobalVariableGet(kH) : 0.0, hi=sameDay ? MathMax(was,m) : (dpl==0.0 ? m : MathMax(m,0.0));
      if(!sameDay) GlobalVariableSet(kD,(double)((long)dayStart));
      if(!sameDay || hi!=was)
        {
         GlobalVariableSet(kH,hi);
         if(!sameDay || nowMs-g_ruHiFlushMs>=30000){ GlobalVariablesFlush(); g_ruHiFlushMs=nowMs; }   // a terminal ended from outside doesn't save them by itself
        }
      g_ruDayHi=hi; overHi=(hi-m>=g_ruDayFromHi);
     }
   // the locks: each lasts its time once it starts (a later win does not lift it)
   long until[4]={0,0,0,0};
   if((g_ruDayLoss>0 && dpl<=-g_ruDayLoss) || overHi) until[1]=g_ruNextDay;
   double slm=RuSesLossMoney();
   if(segNext>0 && ((slm>0 && spl<=-slm) || (g_ruSesTrades>0 && sn>=g_ruSesTrades))) until[2]=segNext;
   if(g_ruBreakUntil>nowUtc) until[3]=g_ruBreakUntil;
   for(int k=1;k<=3;k++)
     {
      string kU=RuKey("u"+IntegerToString(k)), kS=RuKey("s"+IntegerToString(k));
      long gU=GlobalVariableCheck(kU) ? (long)GlobalVariableGet(kU) : 0;
      if(until[k]<=0 && gU>nowUtc) until[k]=gU;
      if(until[k]<=0)
        {
         g_ruLkUntilK[k]=0; g_ruLkStartK[k]=0;
         if(gU>0){ GlobalVariableDel(kU); GlobalVariableDel(kS); }
         continue;
        }
      long st=(gU==until[k] && GlobalVariableCheck(kS)) ? (long)GlobalVariableGet(kS) : 0;
      if(st<=0)
        {
         st=(k==3 && g_ruBreakSet>0) ? g_ruBreakSet : nowUtc;
         if(k!=3 && lastDeal+1>st) st=lastDeal+1;       // the trade that made the lock is never one "opened elsewhere"
         GlobalVariableSet(kU,(double)until[k]); GlobalVariableSet(kS,(double)st);
        }
      g_ruLkUntilK[k]=until[k]; g_ruLkStartK[k]=st;
      if(until[k]>g_ruLkUntil){ g_ruLk=k; g_ruLkUntil=until[k]; g_ruLkStart=st; }
     }
  }
// an order the account's rules do not allow: true, with the code for the app and the words for the chart. copy: a Follow
// account's copy of its Lead's trade - only the locks and the symbols apply (the Lead's own rules timed and sized it).
string RuTrades(int n){ return IntegerToString(n)+((n==1) ? " trade" : " trades"); }
bool RuDayFull(){ return (g_ruDayTrades>0 && g_ruDayCnt>=g_ruDayTrades); }
int  RuWaiting(){ int n=0; for(int i=OrdersTotal()-1;i>=0;i--){ ulong tk=OrderGetTicket(i); if(tk>0 && OrderGetInteger(ORDER_TYPE)>=ORDER_TYPE_BUY_LIMIT) n++; } return n; }
bool RuleRefuse(string sym,double riskMoney,bool copy,string &code,string &text)
  {
   code=""; text="";
   RulesLoad(false); RulesEval(true);
   if(StringLen(g_ruRaw)==0) return false;
   long nowUtc=(long)TimeGMT();
   if(g_ruLk>0)
     {
      string kind=(g_ruLk==1) ? "day" : ((g_ruLk==2) ? "ses" : "brk");
      code="rule:"+kind+":"+IntegerToString(g_ruLkUntil)+":"+IntegerToString(g_ruSeg)+"/"+IntegerToString(g_ruSegN);
      if(g_ruLk==1) text="Daily loss reached. Trading opens again at your next day.";
      else if(g_ruLk==2) text=RuSesName(g_ruSeg)+" session limit reached. Trading opens again when "+RuSesName(g_ruSegN)+" opens.";
      else text="You are on a break. Trading opens again when it ends.";
      return true;
     }
   if(g_ruDayTrades>0)                                                          // v9.28: the account's max trades a day; an order still waiting holds its place
     {
      int wait=(copy || RuDayFull()) ? 0 : RuWaiting();                         // a copy: only what was traded (the Lead's waiting order may be this very one)
      if(g_ruDayCnt+wait>=g_ruDayTrades)
        {
         code="rule:"+(wait>0?"cntw":"cnt")+":"+IntegerToString(g_ruDayUntil)+":"+IntegerToString(g_ruDayTrades);
         text=(wait>0) ? "Daily limit of "+RuTrades(g_ruDayTrades)+": a waiting order holds the last place. Cancel it to place another."
                       : "Daily limit reached ("+RuTrades(g_ruDayTrades)+"). New trades open again at your next day.";
         return true;
        }
     }
   if(StringLen(g_ruSyms)>0)
     {
      string k=RuSymKey(sym); string a[]; int m=StringSplit(g_ruSyms,'/',a); bool ok=false;
      for(int j=0;j<m;j++){ if(StringLen(a[j])==0) continue; if(StringFind(k,a[j])==0 || StringFind(a[j],k)==0){ ok=true; break; } }
      if(!ok){ code="rule:sym:0:"+sym; text=sym+" is not on this account's allowed symbols."; return true; }
     }
   if(copy) return false;
   if(g_ruGapMin>0 && g_ruLastEntry>0 && nowUtc<g_ruLastEntry+(long)g_ruGapMin*60)
     {
      long nx=g_ruLastEntry+(long)g_ruGapMin*60;
      code="rule:gap:"+IntegerToString(nx)+":"+IntegerToString(g_ruGapMin);
      text="Next entry from "+TimeToString((datetime)(nx+BrokerOff()),TIME_MINUTES)+" server time ("+IntegerToString(g_ruGapMin)+" minutes between entries).";
      return true;
     }
   double cap=RuOpenRiskMoney();
   if(cap>0 && riskMoney>0 && g_ruOrk+riskMoney>cap+0.005)
     {
      code="rule:risk:0:"+DoubleToString(g_ruOrk+riskMoney,2)+"/"+DoubleToString(cap,2);
      text="This order would put "+DoubleToString(g_ruOrk+riskMoney,2)+" at risk across your open trades, over your "+DoubleToString(cap,2)+" cap.";
      return true;
     }
   return false;
  }
// the first chart running this EA in this terminal: it also looks after the symbols that have no chart of their own
bool RuCloser()
  {
   string me=MQLInfoString(MQL_PROGRAM_NAME); long low=-1;
   for(long c=ChartFirst(); c>=0; c=ChartNext(c)) if(ChartGetString(c,CHART_EXPERT_NAME)==me){ if(low<0 || c<low) low=c; }
   return (low<0 || low==ChartID());
  }
bool RuHasChart(string sym)
  {
   string me=MQLInfoString(MQL_PROGRAM_NAME);
   for(long c=ChartFirst(); c>=0; c=ChartNext(c)) if(ChartSymbol(c)==sym && ChartGetString(c,CHART_EXPERT_NAME)==me) return true;
   return false;
  }
void RuCancelPending()
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong tk=OrderGetTicket(i); if(tk==0) continue;
      if(trade.OrderDelete(tk)) Print("Session Terminal rules: order ",tk," cancelled - trading is locked.");
     }
  }
// while locked: a trade opened since the lock started, anywhere (MT5's phone app), is closed - never one opened before it, nor one
// older than 30 minutes. Each chart closes its own symbol's; the first chart the symbols with no chart. Asked once every 30 s at most.
void RuCloseElsewhere()
  {
   long nowUtc=(long)TimeGMT(); bool closer=RuCloser();
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i); if(tk==0 || !PositionSelectByTicket(tk)) continue;
      string s=PositionGetString(POSITION_SYMBOL);
      if(s!=_Symbol && !(closer && !RuHasChart(s))) continue;
      long tsrv=(long)PositionGetInteger(POSITION_TIME), tutc=tsrv-SrvOffAt((datetime)tsrv);
      bool hit=false;
      for(int k=1;k<=3;k++) if(g_ruLkUntilK[k]>nowUtc && g_ruLkStartK[k]>0 && tutc>=g_ruLkStartK[k]) hit=true;
      if(!hit || nowUtc-tutc>1800) continue;
      int n=ArraySize(g_ruTriedTk), at=-1;
      for(int j=0;j<n;j++) if(g_ruTriedTk[j]==tk){ at=j; break; }
      if(at>=0 && nowUtc-g_ruTriedAt[at]<30) continue;
      if(at<0){ if(n>=32){ ArrayRemove(g_ruTriedTk,0,1); ArrayRemove(g_ruTriedAt,0,1); n--; } ArrayResize(g_ruTriedTk,n+1); ArrayResize(g_ruTriedAt,n+1); at=n; g_ruTriedTk[at]=tk; }
      g_ruTriedAt[at]=nowUtc;
      double vol=PositionGetDouble(POSITION_VOLUME);
      if(trade.PositionClose(tk))
        {
         string m="Closed "+s+" "+DoubleToString(vol,2)+": it was opened while trading is locked.";
         Print("Session Terminal rules: ",m); Flash(m);
        }
      else Print("Session Terminal rules: could not close ",s," #",tk," (",trade.ResultRetcode(),")");
     }
  }
// once a second: the rules another chart saved, the locks, and what a lock does when it starts
void RulesTick()
  {
   RulesLoad(false);
   RulesEval(false);
   if(g_ruLk>0 && g_ruLkWas==0)
     {
      string m=(g_ruLk==1) ? "Daily loss reached: trading is locked until your next day."
              : ((g_ruLk==2) ? RuSesName(g_ruSeg)+" session limit reached: trading is locked until "+RuSesName(g_ruSegN)+" opens."
              : "Break started: trading is locked until it ends.");
      Flash(m);
      if(g_ruCloseElse && RuCloser()) RuCancelPending();
     }
   g_ruLkWas=g_ruLk;
   if(g_ruDayTrades!=g_ruDayCapWas || g_ruDayCnt!=g_ruDayCntWas)                // v9.28: said once when the last one is used; the panel's box follows
     {
      if(RuDayFull() && g_ruDayCntWas>=0 && g_ruDayCnt>g_ruDayCntWas) Flash("Daily limit reached ("+RuTrades(g_ruDayTrades)+"). New trades open again at your next day.");
      if(RuDayFull() && g_execMode){ g_execMode=false; HideExecutionLines(); }
      bool first=(g_ruDayCapWas<0 && g_ruDayTrades==0);
      if(g_ruDayTrades>0 && RuCloser()) Print("Session Terminal rules: ",g_ruDayCnt," of ",g_ruDayTrades," trades today, every symbol together");
      g_ruDayCapWas=g_ruDayTrades; g_ruDayCntWas=g_ruDayCnt;
      if(!first) BuildPanel();
     }
   if(g_ruLk>0 && g_ruCloseElse) RuCloseElsewhere();
  }
// for the app ("set"): the rules in force here and what they say now
string RulesStateJson()
  {
   return StringFormat(",\"rr\":\"%s\",\"ru\":\"%d|%I64d|%I64d|%s|%s|%d|%I64d|%s|%I64d|%d|%d|%I64d|%s|%d|%I64d\"",g_ruRaw,g_ruLk,g_ruLkUntil,g_ruLkStart,
                       DoubleToString(g_ruDpl,2),DoubleToString(g_ruSpl,2),g_ruSn,g_ruLastEntry,DoubleToString(g_ruOrk,2),g_ruNextDay,g_ruSeg,g_ruSegN,g_ruSegNext,DoubleToString(g_ruDayHi,2),g_ruDayCnt,g_ruDayUntil);
  }

void PlaceTrade()
  {
   if(g_aside){ Flash(AsideMsg()); return; }   // v9.08: the MT5 VPS copy trades this account
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
     { Flash("Trading not allowed - enable Algo Trading."); Warn("Trading not allowed (Algo Trading off)."); return; }
   if(DayLimitReached())
     { Flash(_Symbol+" daily limit reached ("+IntegerToString(g_maxTradesDay)+((g_maxTradesDay==1) ? " trade" : " trades")+"). Paused until your next day."); Warn(_Symbol+" daily trade limit reached - paused until next day."); return; }
   int dir; double entry,slPrice,slPips; string err;
   if(!ResolveForOrder(dir,entry,slPrice,slPips,err)){ Flash("CANNOT TRADE: "+err); Warn(err); return; }
   double riskMoney; double total=CalcLot(slPips,riskMoney);
   if(total<=0){ Warn("Computed lot is zero - check risk settings."); return; }
   if(slPips<=0){ g_ruCode="rule:stop:0:"; Flash("CANNOT TRADE: every order needs a stop."); return; }   // v9.15: never an order without one
   { string rc,rt; if(RuleRefuse(_Symbol,riskMoney,false,rc,rt)){ g_ruCode=rc; Flash("CANNOT TRADE: "+rt); Warn(rt); return; } }   // v9.15: the account's rules

   // Single TP closes the whole position (TP set on the order itself).
   double tpPrice=0.0;
   if(g_tpOn[0])
     {
      double dist;
      if(g_tpMode==TP_BY_RR)
         dist=g_tpVal[0]*slPips*g_pip;
      else
        {                                          // pips: exact distance from entry (no spread)
         dist=g_tpVal[0]*g_pip;
        }
      tpPrice=entry+dir*(dist+AimNetPx());         // v9.17: MT5's TP at the EA's trigger (the aim + the slippage learnt)
     }
   if(g_orderKind==OK_MARKET)
     {
      double rqD=slPips*g_pip; if(g_maxSL>0 && rqD>g_maxSL*g_pip) rqD=g_maxSL*g_pip;   // as the re-anchor below: the stop this trade ends up with
      CpRqSet(_Symbol,slPrice,tpPrice,rqD,(tpPrice>0)?MathAbs(tpPrice-entry):0.0);     // v9.21
     }
   else GlobalVariableDel(CpRqKey(_Symbol,"W"));
   ulong rqT0=GetTickCount64();
   if(!SendOne(dir,NormalizeVolume(total),entry,slPrice,tpPrice)){ Warn("Order failed."); return; }

   // Remember the exact distances the user asked for, so OnTradeTransaction can re-anchor
   // SL/TP to the real fill once the broker confirms it (works on Market Execution, where
   // the synchronous block just below finds no position yet and quietly skips).
   g_reqDir=dir;
   g_reqSLpips=slPips;
   g_reqTPpips=g_tpOn[0] ? ((g_tpMode==TP_BY_RR) ? g_tpVal[0]*slPips : g_tpVal[0]) : 0.0;
   g_anchorPending=true;

   // ---- Re-anchor SL/TP to the REAL fill (market orders only) ----------------
   // The stop and target go out as absolute prices worked out from the quote at the
   // moment of the click. A market order rarely fills exactly there, and because those
   // prices are fixed, a fill 0.2 pips the wrong way makes the stop 0.2 WIDER and the
   // target 0.2 NEARER. Slippage should not be allowed to push the stop past the max the
   // user set. So once the broker reports the true open price, shift both back to the
   // exact distances that were asked for.
   if(g_orderKind==OK_MARKET)
     {
      double realOpen=0.0, curSL=0.0, curTP=0.0; ulong fixTk=0;
      // v9.21: the position is in MT5's list a moment after the send returns. This used to look once, find nothing and leave the stop to
      // AnchorFillSLTP, which waits behind this whole thread (+1.85 s on 3 Nov). Now it waits a moment, for THIS order's position: an
      // older trade on the symbol is not touched. Not there in 300 ms: AnchorFillSLTP, as before.
      ulong rqW0=GetTickCount64();
      while(true)
        {
         for(int _i=PositionsTotal()-1;_i>=0;_i--)
           {
            ulong _tk=PositionGetTicket(_i);
            if(!PositionSelectByTicket(_tk)) continue;
            if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
            if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
            if(g_sendOrder>0 && (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=g_sendOrder) continue;
            realOpen=PositionGetDouble(POSITION_PRICE_OPEN);
            curSL   =PositionGetDouble(POSITION_SL);
            curTP   =PositionGetDouble(POSITION_TP);
            fixTk   =_tk;
            break;
           }
         if(fixTk>0 || GetTickCount64()-rqW0>=300) break;
         Sleep(10);
        }
      PrintFormat("MTM fill: send %I64u ms, position seen %I64u ms later%s",rqW0-rqT0,GetTickCount64()-rqW0,(fixTk>0)?"":" - NOT seen, left to the on-fill re-anchor");
      if(fixTk>0 && realOpen>0 && g_pip>0)
        {
         double tol=g_pip*0.05;
         // The TARGET is a distance you typed; the STOP is a level you picked off the chart.
         // Only the target should follow the fill. This block used to re-anchor both, which
         // fixed a 20-pip target filling as 19.8 but moved the stop 0.2-0.3 pips TOWARDS price
         // on every slipped fill - putting it inside the structure it was deliberately placed
         // beyond, where the wick that would have missed it now takes it out. A slightly wrong
         // risk costs a fraction of an R; a stop moved into the noise costs the whole trade.
         //
         // The stop therefore stays exactly where it was drawn, and is pulled in ONLY when the
         // fill was bad enough to widen it past the Max SL rail - which is the protection this
         // block was actually written for.
         // Same rule as AnchorFillSLTP: exactly the requested distance from the fill. These
         // two disagreed once already - v7.2 changed one and left the other live, and that is
         // the bug that reached a real trade - so they move together.
         double wantSL=NormalizeDouble(realOpen-dir*slPips*g_pip,g_digits);
         if(g_maxSL>0)
           {
            double maxDist=g_maxSL*g_pip;
            if(MathAbs(realOpen-wantSL)>maxDist+tol)
               wantSL=NormalizeDouble(realOpen-dir*maxDist,g_digits);
           }
         // R mode has to measure R from the fill to the stop that is ACTUALLY there, not the
         // one that was asked for, or the target gets sized off a distance the trade never had.
         double slNow=MathAbs(realOpen-wantSL);
         double wantTP=0.0;
         if(g_tpOn[0])
           {
            double d2=(g_tpMode==TP_BY_RR) ? g_tpVal[0]*slNow : g_tpVal[0]*g_pip;
            double aim=NormalizeDouble(realOpen+dir*d2,g_digits);   // v9.16: the aimed target, from the real fill
            GlobalVariableSet(AimKey(fixTk),aim);
            wantTP=NormalizeDouble(aim+dir*AimNetPx(),g_digits);    // ...MT5's at the trigger (v9.17)
           }
         // Only talk to the broker if the fill actually moved something, and never set a
         // stop the broker will reject for sitting inside its minimum stop distance.
         bool needSL=(MathAbs(wantSL-curSL)>tol);
         bool needTP=(g_tpOn[0] && MathAbs(wantTP-curTP)>tol);
         if(needSL || needTP)
           {
            double stopLvl=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*g_point;
            double refBid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
            double refAsk=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
            double cmpSL=(dir>0)?refBid:refAsk;
            bool okSL=(stopLvl<=0) || (MathAbs(cmpSL-wantSL)>=stopLvl);
            bool okTP=(!g_tpOn[0]) || (stopLvl<=0) || (MathAbs(cmpSL-wantTP)>=stopLvl);
            if(okSL && okTP)
              {
               // Diagnostic: log every re-anchor so the Experts tab shows the fill price and
               // the exact SL/TP distances applied. If SL/TP still read 0.2 off after this,
               // these lines say whether the modify ran, and whether the broker accepted it.
               ulong rqM0=GetTickCount64();
               bool okMod=trade.PositionModify(fixTk,wantSL,g_tpOn[0]?wantTP:curTP);
               if(okMod && g_tpOn[0]) AimSetB(fixTk,wantTP);   // v9.17: the TP the EA set
               if(okMod && wantSL>0) GlobalVariableSet(RiskKey(fixTk),MathAbs(realOpen-wantSL));   // v9.21: as AnchorFillSLTP (v9.04): R is the anchored stop, which now lands here
               if(okMod) g_anchorPending=false;   // v9.21: done. Left set, the on-fill re-anchor arrived later and moved a stop dragged in those first moments back (found on the demo, 3 Nov 2026)
               PrintFormat("MTM re-anchor took %I64u ms, %I64u ms after the send began",GetTickCount64()-rqM0,GetTickCount64()-rqT0);
               double appTP=g_tpOn[0]?wantTP:curTP;
               Print("MTM re-anchor: fill=",DoubleToString(realOpen,g_digits),
                     "  SL ",DoubleToString(curSL,g_digits),"->",DoubleToString(wantSL,g_digits),
                     " (",DoubleToString(MathAbs(realOpen-wantSL)/g_pip,1)," pips)",
                     "  TP ",DoubleToString(curTP,g_digits),"->",DoubleToString(appTP,g_digits),
                     " (",DoubleToString(g_tpOn[0]?MathAbs(realOpen-wantTP)/g_pip:0.0,1)," pips)",
                     "  modify=",(okMod?"OK":"FAILED")," ret=",(int)trade.ResultRetcode());
              }
            else
               Print("MTM re-anchor BLOCKED by broker min stop distance (",DoubleToString(stopLvl/g_pip,1),
                     " pips): wanted SL=",DoubleToString(wantSL,g_digits)," TP=",DoubleToString(wantTP,g_digits),
                     " at fill=",DoubleToString(realOpen,g_digits),". Left at SL=",DoubleToString(curSL,g_digits),
                     " TP=",DoubleToString(curTP,g_digits)," - the broker will not allow a stop this tight.");
           }
         else
            Print("MTM re-anchor: fill=",DoubleToString(realOpen,g_digits),
                  " matched the click within ",DoubleToString(tol/g_pip,2),
                  " pips - SL=",DoubleToString(curSL,g_digits)," TP=",DoubleToString(curTP,g_digits),
                  " already at the requested distance, no change.");
         if(!needSL && !needTP) g_anchorPending=false;   // v9.21: nothing left for the on-fill re-anchor
        }
     }

   // v9.25 (24 Nov 2026, Nestor: "it took at least 2 to 3 seconds for me to see the trade lines on the chart"): an order from Live Charts
   // is answered HERE, the moment its stop is on the fill. This chart's own lines and panel below took ~0.9 s more under Wine before the
   // answer went (9 Nov: re-anchor 36.216, "Placed order" 36.694, the answer 37.086), and the app draws the trade from it.
   if(g_lwOpenCid!="") LwAckEarly(dir);

   // ---- Session Terminal: remember this trade's detail, stamped to the position at entry ----
   g_pendSL=slPips; g_pendRisk=riskMoney;
   if(g_tpOn[0])
     {
      if(g_tpMode==TP_BY_RR){ g_pendTPr=g_tpVal[0];           g_pendTPp=g_tpVal[0]*slPips; }
      else                  { g_pendTPp=g_tpVal[0];           g_pendTPr=(slPips>0)?g_tpVal[0]/slPips:0; }
     }
   else { g_pendTPr=0; g_pendTPp=0; }
   g_pendValid=true;

   g_execMode=false;
   ClearEntryLines();          // removes SL/TP/entry lines and their labels

   // Fixed light-grey line at the ACTUAL fill price (non-draggable, marks your entry).
   double fill=entry;
   double pe; int pd;
   if(PositionsEntry(pe,pd)) fill=pe;   // use the broker's real fill if available
   // ---- Session Terminal: re-measure SL from the ACTUAL fill to the ACTUAL stop ----
   // A market BUY fills at the ask, a SELL at the bid, so the real risk is the nominal
   // line-to-line distance PLUS the spread. Read the live position's real open + stop and
   // restamp g_pendSL (and keep the TP metrics consistent). Falls back to nominal slPips.
   {
      double posSL=0.0;
      for(int _i=PositionsTotal()-1;_i>=0;_i--)
        {
         ulong _tk=PositionGetTicket(_i);
         if(!PositionSelectByTicket(_tk)) continue;
         if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
         posSL=PositionGetDouble(POSITION_SL);
         break;
        }
      if(posSL>0 && g_pip>0)
        {
         double realSL=MathAbs(fill-posSL)/g_pip;
         if(realSL>0)
           {
            g_pendSL=realSL;
            if(g_tpOn[0])
              {
               if(g_tpMode==TP_BY_RR) g_pendTPp=g_tpVal[0]*realSL;
               else                   g_pendTPr=(realSL>0)?g_tpVal[0]/realSL:0;
              }
           }
        }
   }
   EnsureHLine(LN_EFILL,fill,EntryLineColour(),STYLE_SOLID,false);

   // NOW create the draggable break-even line (only appears after a trade).
   // v9.06 (Nestor, 19 Oct 2026: "the be line should appear half way in between the entry line and tp line, like it used to"): HALFWAY
   // between the entry and the TP. It sat "5 units inside the TP" - 5 pips on EURUSD, but 5 POINTS (0.05) on gold counted in points,
   // which put it on the TP line itself.
   g_beArmed=false;
   if(g_useBE)
     {
      double bePrice;
      if(tpPrice>0) bePrice=NormalizeDouble(fill+(tpPrice-fill)*0.5,g_digits);   // halfway to the TP
      else          bePrice=fill+dir*g_beRR*slPips*g_pip; // no TP set -> fall back to R distance
      EnsureHLine(LN_BE,bePrice,COL_LINE_BE,STYLE_SOLID,true);
      SetLineText(TX_BE,bePrice,"BE",COL_LINE_BE);
      g_beTrigger=bePrice; g_beDir=dir; g_beArmed=true; g_beFails=0;
     }
   else g_beDir=dir;   // remember direction in case BE is switched on mid-trade
   Print(StringFormat("Placed order. %s SLpips=%.1f Lot=%.2f",dir>0?"BUY":"SELL",slPips,total));
   BuildPanel();
  }

// Bring the BE line into line with g_useBE on a position that is already open. Extracted
// from the old per-card toggle so the master switch drives identical behaviour rather than
// a second copy that can drift from it.
void ApplyBEState()
  {
   double pe; int pd;
   if(!PositionsEntry(pe,pd)) return;
   if(g_useBE)
     {
      // read the position's TP so we can park BE near it (safe, away from price)
      double ptp=0;
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         ulong tk=PositionGetTicket(i);
         if(!PositionSelectByTicket(tk)) continue;
         if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
         ptp=ShownTP(tk,PositionGetDouble(POSITION_TP)); break;   // v9.16: halfway to the aim
        }
      double bePrice;
      if(ptp>0) bePrice=NormalizeDouble(pe+(ptp-pe)*0.5,g_digits);   // v9.06: halfway to the TP
      else
        {
         int cnt; double slp=PositionsSL(cnt);
         double slDist=(slp>0)?MathAbs(pe-slp):g_minSL*g_pip;
         bePrice=pe+pd*g_beRR*slDist;                   // no TP -> fall back to R distance
        }
      EnsureHLine(LN_BE,bePrice,COL_LINE_BE,STYLE_SOLID,true);
      SetLineText(TX_BE,bePrice,"BE",COL_LINE_BE);
      g_beTrigger=bePrice; g_beDir=pd; g_beArmed=true; g_beFails=0;
     }
   else { ObjectDelete(0,LN_BE); ObjectDelete(0,TX_BE); g_beArmed=false; }
  }

// Everything the panel's ON/OFF governs, driven from one switch on the title bar.
// EA activity, the take-profit, the break-even line and the chart-scale lock move together:
// one control, one state, nothing left half-on in a card you cannot see while collapsed.
void MasterSet(bool on)
  {
   g_active=on;
   if(!g_active){ g_execMode=false; HideExecutionLines(); HideAllVisuals(); }
   else UpdateManageLine();
   g_pausedByLimit=false;              // manual toggle = the user owns the ACTIVE state now

   g_tpOn[0]=on;
   g_useBE =on; ApplyBEState();

   if(g_scaleLock!=on){ g_scaleLock=on; if(on) ApplyScaleLock(); else ReleaseScaleLock(); }

   if(g_execMode) RedrawTargets();
   SaveState(); BuildPanel();
  }

// The BE offset in PRICE, for one position's stop distance. In pips mode the stop
// distance is irrelevant; in R mode it is the whole point - 0.5R is 2 pips on a 4-pip
// stop and 3 on a 6-pip one, which is a different stop on every trade.
// Falls back to treating the number as pips when the stop distance is unknown, so a
// missing SL can never silently place the stop AT entry.
double BEOffsetPx(double slDistPx)
  {
   if(g_beOffMode==BEOFF_BY_RR)
     {
      if(slDistPx>0) return g_beOffset*slDistPx;
      return g_beOffset*g_pip;
     }
   return g_beOffset*g_pip;
  }

// BE retry state. The move used to be fire-and-forget: PositionModify's result was never read
// and g_beArmed was cleared regardless, so ONE rejected request killed the BE for the rest of
// the trade - silently. Proven on 2026-08-20 on a fresh prop account: the server refuses
// modifications until its terms dialog is accepted, price touched the trigger, the one attempt
// bounced, and the stop never moved. Transient rejections (context busy, requotes, that terms
// gate) deserve another go; only a run of failures should give up, and loudly.
datetime g_beLastTry = 0;
int      g_beFails   = 0;
#define BE_RETRY_SECS  3     // at most one attempt per 3s while price holds beyond the trigger
#define BE_MAX_FAILS   20    // then give up with a visible warning (~1 minute of refusals)

//==================================================================
//  ORIGINAL RISK PER POSITION
//  BE sizes its offset in R, and R has to mean the risk you TOOK, not the stop as it currently
//  stands. Reading POSITION_SL at BE time meant widening a stop by hand silently inflated the
//  offset: a 4-pip stop dragged out to 17 turns a 0.25R offset from 1 pip into 4.3, and the EA
//  then asks the server for a level price has never reached - rejected as invalid stops until
//  the retry budget runs out, which looks exactly like "BE never triggered".
//  Stamped once per ticket and held in a GlobalVariable so it survives a restart mid-trade.
//==================================================================
string RiskKey(ulong tk){ return StateKey("R"+IntegerToString((long)tk)); }
double RecallRisk(ulong tk){ string k=RiskKey(tk); return GlobalVariableCheck(k)?GlobalVariableGet(k):0.0; }

// Stamp every managed position that has not been stamped yet. Idempotent on purpose - it runs
// every tick and a position keeps whatever it was stamped with the FIRST time it was seen with
// a stop, so a later manual drag can never overwrite it.
void CaptureEntryRisk()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      if(RecallRisk(tk)>0) continue;                  // already stamped - never overwrite
      double sl=PositionGetDouble(POSITION_SL);
      if(sl<=0) continue;                             // no stop on it yet; try again next tick
      double d=MathAbs(PositionGetDouble(POSITION_PRICE_OPEN)-sl);
      if(d>0) GlobalVariableSet(RiskKey(tk),d);
     }
  }

// Drop stamps once the symbol is flat, so the terminal's global list cannot grow without bound.
void PurgeEntryRisk()
  {
   string pre=StateKey("R");
   for(int i=GlobalVariablesTotal()-1;i>=0;i--)
     {
      string nm=GlobalVariableName(i);
      if(StringFind(nm,pre)==0) GlobalVariableDel(nm);
     }
  }

void BreakEvenAll()
  {
   if(g_beFails>0 && (TimeCurrent()-g_beLastTry)<BE_RETRY_SECS) return;   // rate-limit retries
   g_beLastTry=TimeCurrent();
   bool allOk=true, deferred=false;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      long type=PositionGetInteger(POSITION_TYPE);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double tp=PositionGetDouble(POSITION_TP);
      int d=(type==POSITION_TYPE_BUY)?+1:-1;
      double curSl=PositionGetDouble(POSITION_SL);
      // R comes from the stop this trade was OPENED with, so moving the stop by hand before BE
      // fires cannot shift where BE puts it. The live stop and then the panel are fallbacks only,
      // for a position carrying no stamp (EA attached mid-trade).
      double slDist=RecallRisk(tk);
      if(slDist<=0) slDist=(curSl>0) ? MathAbs(open-curSl)
                                     : ((g_reqSLpips>0) ? g_reqSLpips*g_pip : 0.0);
      double want=NormalizeDouble(open+d*BEOffsetPx(slDist),_Digits);
      // Already at or past the planned stop? Re-sending it comes back as "no changes" and would
      // burn the retry budget for nothing.
      if(curSl>0 && ((d>0 && curSl>=want-g_point*0.5)||(d<0 && curSl<=want+g_point*0.5))) continue;
      // A level price has not reached cannot BE a stop: a buy's must sit below the bid and a
      // sell's above the ask, both clear of the broker's stops level. Asking anyway is refused as
      // invalid stops, so hold - MonitorBE brings us straight back when price gets there.
      double bidNow=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      double askNow=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
      double stopsLvl=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*g_point;
      if((d>0 && want>bidNow-stopsLvl)||(d<0 && want<askNow+stopsLvl)) { deferred=true; continue; }
      if(!trade.PositionModify(tk,want,tp))
        {
         if(trade.ResultRetcode()==TRADE_RETCODE_POSITION_CLOSED) continue;   // v9.16: closed meanwhile (at its aimed target, the same tick): nothing to move
         allOk=false;
         Print(StringFormat("BE move REJECTED for #%I64u: %d %s",tk,trade.ResultRetcode(),trade.ResultRetcodeDescription()));
        }
     }
   if(!allOk)
     {
      g_beFails++;
      if(g_beFails==1) Warn("BE move rejected by the server - retrying. On a new account, accept the broker's terms dialog.");
      if(g_beFails<BE_MAX_FAILS) return;                 // stay ARMED: MonitorBE brings us back while price holds
      Warn("BE move failed "+IntegerToString(BE_MAX_FAILS)+" times - giving up. Move the stop manually.");
     }
   // Waiting on price is not a failure: stay armed and keep the line up, no retry counted.
   if(deferred) return;
   g_beFails=0;
   g_beArmed=false; ObjectDelete(0,LN_BE); ObjectDelete(0,TX_BE);
   int cnt; double sl=PositionsSL(cnt);   // keep the draggable SL line on the new stop
   if(sl>0 && ObjectFind(0,LN_MSL)>=0) ObjectSetDouble(0,LN_MSL,OBJPROP_PRICE,sl);
   ChartRedraw();
  }
void CancelPending()
  {
   if(g_aside){ Flash(AsideMsg()); return; }   // v9.08
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong tk=OrderGetTicket(i);
      if(!OrderSelect(tk)) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if(!CpMine(OrderGetInteger(ORDER_MAGIC))) continue;
      trade.OrderDelete(tk);
     }
  }
void CloseAll()
  {
   if(g_aside){ Flash(AsideMsg()); return; }   // v9.08
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(!CpMine(PositionGetInteger(POSITION_MAGIC))) continue;
      trade.PositionClose(tk);
     }
   g_beArmed=false;
  }
void RiskOffHalf()
  {
   if(g_aside){ Flash(AsideMsg()); return; }   // v9.08
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(!CpMine(PositionGetInteger(POSITION_MAGIC))) continue;
      double vol=PositionGetDouble(POSITION_VOLUME);
      double half=NormalizeVolume(vol/2.0);
      if(half>=g_volMin && half<vol) trade.PositionClosePartial(tk,half);
     }
  }

// Cycle MARKET -> LIMIT -> STOP. Reachable ONLY from the panel "Order type" button now (the
// keyboard shortcut that used to call this was disabled — it was a stray Backspace, left over
// from editing a panel number field, that silently flipped MARKET->LIMIT). A button click is a
// deliberate action, so it must always work — including while the EA is toggled off (e.g. to set
// the order type before turning it on). No g_active guard here.
void SwitchOrderKind(){ g_orderKind=(ENUM_ORDER_KIND)(((int)g_orderKind+1)%3); if(g_execMode) ShowExecutionLines(); BuildPanel(); }
void CycleRiskMode(){ g_riskMode=(ENUM_RISK_MODE)(((int)g_riskMode+1)%3); BuildPanel(); }
void ToggleExecMode(){ if(!g_active) return; if(g_aside){ Flash(AsideMsg()); return; } if(!g_execMode && g_copyRole==CR_FOLLOW){ Warn("Follow account: execution mode stays off - trade on the Lead."); return; } if(!g_execMode && DayLimitReached()){ Flash(_Symbol+" daily limit reached ("+IntegerToString(g_maxTradesDay)+((g_maxTradesDay==1) ? " trade" : " trades")+"). Execution stays off until your next day."); Warn(_Symbol+" daily trade limit reached - execution disabled."); return; } if(!g_execMode){ RulesLoad(false); RulesEval(true); if(RuDayFull()){ Warn("Daily limit reached ("+RuTrades(g_ruDayTrades)+") - execution opens again at your next day."); return; } } g_execMode=!g_execMode; if(g_execMode) ShowExecutionLines(); else HideExecutionLines(); BuildPanel(); }

//==================================================================
//  TRAILING STOPS
//  Sits alongside break-even rather than replacing it: BE has its own trigger and offset, and
//  both only ever move a stop FORWARD, so whichever reaches further wins and neither can undo
//  the other.
//==================================================================
// The ladder is symbol-wide - one T1 line, not one per position - so its per-trade state is
// stored that way too, stamped with the ticket it was built for. Anything restored against a
// different ticket is discarded, otherwise a restart would drop the last trade's triggers onto
// the next one. Keys start with an uppercase T so they cannot collide with the lower-case
// settings keys (tpMode, tsUnit, tsOn0...) or with the "R" risk stamps.
ulong TrailOwnerTicket()
  {
   ulong best=0;
   for(int p=PositionsTotal()-1;p>=0;p--)
     {
      ulong tk=PositionGetTicket(p);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      if(best==0 || tk<best) best=tk;      // oldest ticket: the trade the ladder was built on
     }
   return best;
  }

void SaveTrailState()
  {
   ulong own=TrailOwnerTicket();
   if(own==0) return;
   GlobalVariableSet(StateKey("Towner"),(double)own);
   for(int i=0;i<TS_MAX;i++)
     {
      GlobalVariableSet(StateKey("Ttrg"+IntegerToString(i)),g_tsTrig[i]);
      GlobalVariableSet(StateKey("Tfir"+IntegerToString(i)),g_tsFired[i]?1:0);
     }
  }

bool RestoreTrailState()
  {
   if(!GlobalVariableCheck(StateKey("Towner"))) return false;
   ulong own=(ulong)GlobalVariableGet(StateKey("Towner"));
   if(own==0 || own!=TrailOwnerTicket()) return false;      // a different trade: start fresh
   for(int i=0;i<TS_MAX;i++)
     {
      string kt=StateKey("Ttrg"+IntegerToString(i)), kf=StateKey("Tfir"+IntegerToString(i));
      if(GlobalVariableCheck(kt)) g_tsTrig[i] =GlobalVariableGet(kt);
      if(GlobalVariableCheck(kf)) g_tsFired[i]=(GlobalVariableGet(kf)>0.5);
     }
   return true;
  }

void PurgeTrailState()
  {
   string pre=StateKey("T");
   for(int i=GlobalVariablesTotal()-1;i>=0;i--)
     {
      string nm=GlobalVariableName(i);
      if(StringFind(nm,pre)==0) GlobalVariableDel(nm);
     }
  }

bool   TsActive(int i){ return (i>=0 && i<g_tsCount); }
string TsName(int i){ return LN_TS+IntegerToString(i); }
string TsTxt (int i){ return TX_TS+IntegerToString(i); }
string TsLbl (int i){ return "T"+IntegerToString(i+1); }

// Where step i sends the stop, as a distance PAST the entry. Uses the same stamped entry risk
// as BE, so dragging the live stop by hand cannot rescale the ladder.
double TrailDestPx(int i,double rpx)
  { return (g_tsUnit==BEOFF_BY_RR) ? g_tsDest[i]*rpx : g_tsDest[i]*g_pip; }

// Grey a consumed step out and stop it being dragged - a trigger that has already moved the
// stop must not be re-armed by accident, while every step still ahead stays draggable.
void LockTrailLine(int i)
  {
   string n=TsName(i);
   if(ObjectFind(0,n)<0) return;
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_SELECTED,false);
   ObjectSetInteger(0,n,OBJPROP_COLOR,COL_LINE_TSD);
   SetLineText(TsTxt(i),LinePrice(n),TsLbl(i),COL_LINE_TSD);
  }

void HideTrailLines()
  {
   for(int i=0;i<TS_MAX;i++)
     {
      ObjectDelete(0,TsName(i));
      ObjectDelete(0,TsTxt(i));
      g_tsFired[i]=false;
     }
   g_tsArmed=false;
  }

// Idempotent: creates whatever is missing and leaves the rest alone. Called from
// UpdateManageLine so it covers a fresh entry AND the EA being attached or restarted
// mid-trade, where no entry path ever ran. Defaults step i to (i+1)R out, which is only a
// starting position - the point is to drag each one onto real structure.
void EnsureTrailLines(double entry,int dir)
  {
   // New owning trade, or first sight after a restart? Take back whatever was saved against
   // THIS ticket; if nothing matches, start the ladder clean.
   static ulong s_owner=0;
   ulong own=TrailOwnerTicket();
   if(own!=s_owner)
     {
      s_owner=own;
      if(!RestoreTrailState())
         for(int k=0;k<TS_MAX;k++){ g_tsTrig[k]=0.0; g_tsFired[k]=false; }
     }
   double rpx=0, ptp=0;
   for(int p=PositionsTotal()-1;p>=0;p--)
     {
      ulong tk=PositionGetTicket(p);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      rpx=RecallRisk(tk);
      if(rpx<=0)
        {
         double cs=PositionGetDouble(POSITION_SL);
         if(cs>0) rpx=MathAbs(PositionGetDouble(POSITION_PRICE_OPEN)-cs);
        }
      ptp=ShownTP(tk,PositionGetDouble(POSITION_TP));   // v9.16: the aim
      break;
     }
   if(rpx<=0) rpx=g_pip*((g_reqSLpips>0)?g_reqSLpips:10.0);
   // v9.06: how far apart the steps park beyond the TP - see StepGap
   // Fresh triggers park just BEYOND the take-profit, where price cannot reach them: TP closes
   // the trade first, so a step can never fire before you have dragged it onto the structure you
   // actually meant. Stacked 5 pips apart so four of them stay readable and separately grabbable.
   //
   // With no TP set there is nothing to hide behind, so they fall back to R multiples from entry
   // - or from the market when the market is already further along, since adding a step mid-trade
   // is the normal case now the ladder starts empty, and a default placed where price has already
   // been would fire on the very next tick.
   double base=entry;
   double mkt =(dir>0) ? SymbolInfoDouble(_Symbol,SYMBOL_BID) : SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   if((dir>0 && mkt>base)||(dir<0 && mkt<base)) base=mkt;
   bool any=false;
   for(int i=0;i<TS_MAX;i++)
     {
      if(!TsActive(i)){ ObjectDelete(0,TsName(i)); ObjectDelete(0,TsTxt(i)); continue; }
      if(g_tsFired[i])
        {
         // Consumed. After a restart the greyed line no longer exists, so redraw it - a ladder
         // that silently omits the steps already taken reads as though they never fired.
         if(ObjectFind(0,TsName(i))<0 && g_tsTrig[i]>0)
            EnsureHLine(TsName(i),g_tsTrig[i],COL_LINE_TSD,STYLE_DOT,false);
         LockTrailLine(i);
         continue;
        }
      if(ObjectFind(0,TsName(i))<0)
        {
         if(g_tsTrig[i]<=0)                                    // a restored trigger wins
            g_tsTrig[i]=(ptp>0) ? ptp+dir*(i+1)*StepGap(rpx)
                                : base+dir*(i+1)*rpx;
         EnsureHLine(TsName(i),g_tsTrig[i],COL_LINE_TS,STYLE_DOT,true);
        }
      SetLineText(TsTxt(i),LinePrice(TsName(i)),TsLbl(i),COL_LINE_TS);
      any=true;
     }
   g_tsArmed=any;
  }

// Everything the stop has now overtaken is finished. A gap that clears T1, T2 and T3 at once
// applies the FURTHEST of them and retires all three, instead of leaving the earlier steps
// armed to fire later and drag the stop back down.
void MarkTrailConsumed(int applied,double rpx)
  {
   double lvl=TrailDestPx(applied,rpx);
   for(int i=0;i<TS_MAX;i++)
     {
      if(!TsActive(i) || g_tsFired[i]) continue;
      if(TrailDestPx(i,rpx)<=lvl){ g_tsFired[i]=true; LockTrailLine(i); }
     }
   SaveTrailState();
  }

void MonitorTrail()
  {
   if(!g_tsArmed) return;
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double stopsLvl=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*g_point;
   for(int p=PositionsTotal()-1;p>=0;p--)
     {
      ulong tk=PositionGetTicket(p);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      long type=PositionGetInteger(POSITION_TYPE);
      int  d   =(type==POSITION_TYPE_BUY)?+1:-1;
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double tp  =PositionGetDouble(POSITION_TP);
      double cur =PositionGetDouble(POSITION_SL);
      double rpx =RecallRisk(tk);
      if(rpx<=0) rpx=(cur>0) ? MathAbs(open-cur)
                             : ((g_reqSLpips>0) ? g_reqSLpips*g_pip : 0.0);
      if(rpx<=0) continue;
      // Furthest reached step wins, so one price move makes one stop move.
      int best=-1;
      for(int i=0;i<TS_MAX;i++)
        {
         if(!TsActive(i) || g_tsFired[i]) continue;
         bool hit=(d>0) ? (bid>=g_tsTrig[i]) : (ask<=g_tsTrig[i]);
         if(!hit) continue;
         if(best<0 || TrailDestPx(i,rpx)>TrailDestPx(best,rpx)) best=i;
        }
      if(best<0) continue;
      double want=NormalizeDouble(open+d*TrailDestPx(best,rpx),_Digits);
      // Never backwards. If the stop is already at or past this step there is nothing to send,
      // but the step is still finished - retire it so it cannot fire again later.
      if(cur>0 && ((d>0 && want<=cur)||(d<0 && want>=cur))){ MarkTrailConsumed(best,rpx); continue; }
      // Never a level price has not reached: that is refused as invalid stops. Stay armed and
      // come back when there is room, exactly as BE now does.
      if((d>0 && want>bid-stopsLvl)||(d<0 && want<ask+stopsLvl)) continue;
      if(trade.PositionModify(tk,want,tp))
        {
         MarkTrailConsumed(best,rpx);
         if(ObjectFind(0,LN_MSL)>=0) ObjectSetDouble(0,LN_MSL,OBJPROP_PRICE,want);
        }
      else
         Print(StringFormat("Trail %s REJECTED for #%I64u: %d %s",
               TsLbl(best),tk,trade.ResultRetcode(),trade.ResultRetcodeDescription()));
     }
  }

//==================================================================
//  PARTIAL CLOSES (v8.87)
//  Built like the trailing ladder above (symbol-wide, one P1 line, per-trade state stamped with the
//  owning ticket so a restart takes it back and the next trade starts clean). Keys start with an
//  uppercase P - nothing else uses one.
//==================================================================
void SavePcState()
  {
   ulong own=TrailOwnerTicket();
   if(own==0) return;
   GlobalVariableSet(StateKey("Powner"),(double)own);
   for(int i=0;i<PC_MAX;i++)
     {
      GlobalVariableSet(StateKey("Ptrg"+IntegerToString(i)),g_pcTrig[i]);
      GlobalVariableSet(StateKey("Pfir"+IntegerToString(i)),g_pcFired[i]?1:0);
     }
  }
bool RestorePcState()
  {
   if(!GlobalVariableCheck(StateKey("Powner"))) return false;
   ulong own=(ulong)GlobalVariableGet(StateKey("Powner"));
   if(own==0 || own!=TrailOwnerTicket()) return false;      // a different trade: start fresh
   for(int i=0;i<PC_MAX;i++)
     {
      string kt=StateKey("Ptrg"+IntegerToString(i)), kf=StateKey("Pfir"+IntegerToString(i));
      if(GlobalVariableCheck(kt)) g_pcTrig[i] =GlobalVariableGet(kt);
      if(GlobalVariableCheck(kf)) g_pcFired[i]=(GlobalVariableGet(kf)>0.5);
     }
   return true;
  }
void PurgePcState()
  {
   string pre=StateKey("P");
   for(int i=GlobalVariablesTotal()-1;i>=0;i--)
     {
      string nm=GlobalVariableName(i);
      if(StringFind(nm,pre)==0) GlobalVariableDel(nm);
     }
  }
bool   PcActive(int i){ return (i>=0 && i<g_pcCount); }
string PcName(int i){ return LN_PC+IntegerToString(i); }
string PcTxt (int i){ return TX_PC+IntegerToString(i); }
string PcLbl (int i){ return "P"+IntegerToString(i+1); }
string PcLineLbl(int i){ return PcLbl(i)+"  "+DoubleToString(g_pcPct[i],0)+"%"; }
void LockPcLine(int i)
  {
   string n=PcName(i);
   if(ObjectFind(0,n)<0) return;
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_SELECTED,false);
   ObjectSetInteger(0,n,OBJPROP_COLOR,COL_LINE_TSD);
   SetLineText(PcTxt(i),LinePrice(n),PcLineLbl(i),COL_LINE_TSD);
  }
void HidePcLines()
  {
   for(int i=0;i<PC_MAX;i++)
     {
      ObjectDelete(0,PcName(i));
      ObjectDelete(0,PcTxt(i));
      g_pcFired[i]=false; g_pcFails[i]=0;
     }
   g_pcArmed=false;
  }
// The size the position was opened with: every IN deal of it. A partial already taken (by the ladder,
// by hand, or by RiskOffHalf) does not shrink it, so the shares keep meaning what they said.
double OrigVolume(ulong posId)
  {
   if(!HistorySelectByPosition(posId)) return 0.0;
   double v=0.0;
   for(int i=0;i<HistoryDealsTotal();i++)
     {
      ulong dt=HistoryDealGetTicket(i);
      if(dt==0) continue;
      long e=HistoryDealGetInteger(dt,DEAL_ENTRY);
      if(e==DEAL_ENTRY_IN || e==DEAL_ENTRY_INOUT) v+=HistoryDealGetDouble(dt,DEAL_VOLUME);
     }
   return v;
  }
// Idempotent, like EnsureTrailLines. Fresh triggers park beyond the TP, between the T lines (TP + 7.5,
// 12.5, ... pips), so neither ladder hides the other; with no TP they start at R multiples from the
// entry, or from the market when it is already further along.
void EnsurePcLines(double entry,int dir)
  {
   static ulong s_owner=0;
   ulong own=TrailOwnerTicket();
   if(own!=s_owner)
     {
      s_owner=own;
      if(!RestorePcState())
         for(int k=0;k<PC_MAX;k++){ g_pcTrig[k]=0.0; g_pcFired[k]=false; g_pcFails[k]=0; }
     }
   double rpx=0, ptp=0;
   for(int p=PositionsTotal()-1;p>=0;p--)
     {
      ulong tk=PositionGetTicket(p);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      rpx=RecallRisk(tk);
      if(rpx<=0)
        {
         double cs=PositionGetDouble(POSITION_SL);
         if(cs>0) rpx=MathAbs(PositionGetDouble(POSITION_PRICE_OPEN)-cs);
        }
      ptp=ShownTP(tk,PositionGetDouble(POSITION_TP));   // v9.16: the aim
      break;
     }
   if(rpx<=0) rpx=g_pip*((g_reqSLpips>0)?g_reqSLpips:10.0);
   double base=entry;
   double mkt =(dir>0) ? SymbolInfoDouble(_Symbol,SYMBOL_BID) : SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   if((dir>0 && mkt>base)||(dir<0 && mkt<base)) base=mkt;
   bool any=false;
   for(int i=0;i<PC_MAX;i++)
     {
      if(!PcActive(i)){ ObjectDelete(0,PcName(i)); ObjectDelete(0,PcTxt(i)); continue; }
      if(g_pcFired[i])
        {
         if(ObjectFind(0,PcName(i))<0 && g_pcTrig[i]>0)
            EnsureHLine(PcName(i),g_pcTrig[i],COL_LINE_TSD,STYLE_DASH,false);
         LockPcLine(i);
         continue;
        }
      if(ObjectFind(0,PcName(i))<0)
        {
         if(g_pcTrig[i]<=0)                                    // a restored trigger wins
            g_pcTrig[i]=(ptp>0) ? ptp+dir*((i+1)+0.5)*StepGap(rpx)
                                : base+dir*(i+1)*rpx;
         EnsureHLine(PcName(i),g_pcTrig[i],COL_LINE_PC,STYLE_DASH,true);
        }
      SetLineText(PcTxt(i),LinePrice(PcName(i)),PcLineLbl(i),COL_LINE_PC);
      any=true;
     }
   g_pcArmed=any;
  }
// Price reached a P line: close that step's share of each position's ORIGINAL size. A share below the
// broker's minimum lot is skipped (said on the chart); one that would leave less than the minimum, or
// more than is left, closes the rest. A refused close stays armed and retries next tick, five times.
void MonitorPartials()
  {
   if(!g_pcArmed) return;
   double pe; int pd;
   if(!PositionsEntry(pe,pd)) return;
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID), ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   for(int i=0;i<PC_MAX;i++)
     {
      if(!PcActive(i) || g_pcFired[i] || g_pcTrig[i]<=0) continue;
      bool hit=(pd>0) ? (bid>=g_pcTrig[i]) : (ask<=g_pcTrig[i]);
      if(!hit) continue;
      bool ok=true;
      for(int p=PositionsTotal()-1;p>=0;p--)
        {
         ulong tk=PositionGetTicket(p);
         if(!PositionSelectByTicket(tk)) continue;
         if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
         double vol=PositionGetDouble(POSITION_VOLUME);
         ulong posid=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
         double orig=OrigVolume(posid); if(orig<vol) orig=vol;
         double raw=orig*g_pcPct[i]/100.0;
         if(raw<g_volMin-1e-9)
           {
            Flash(PcLbl(i)+": "+DoubleToString(raw,2)+" lots is below the broker minimum ("+DoubleToString(g_volMin,2)+") - skipped.");
            continue;
           }
         double cut=(g_volStep>0) ? NormalizeDouble(MathFloor(raw/g_volStep+1e-9)*g_volStep,g_volDigits) : raw;
         bool all=(cut>=vol-1e-9) || (vol-cut<g_volMin-1e-9);
         bool done;
         if(all){ g_pcClosing=posid; WhySet(posid,"pc"); done=trade.PositionClose(tk); if(!done){ g_pcClosing=0; WhyDrop(posid); } }
         else done=trade.PositionClosePartial(tk,cut);
         if(!done)
           {
            ok=false;
            Print(StringFormat("Partial close %s REJECTED for #%I64u: %d %s",PcLbl(i),tk,trade.ResultRetcode(),trade.ResultRetcodeDescription()));
           }
        }
      if(ok || ++g_pcFails[i]>=5)
        {
         if(!ok) Warn("Partial close "+PcLbl(i)+" failed 5 times - giving up. Close it by hand.");
         g_pcFired[i]=true; g_pcFails[i]=0;
         LockPcLine(i);
         SavePcState();
        }
     }
  }

void MonitorBE()
  {
   if(!g_beArmed) return;
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   if((g_beDir>0 && bid>=g_beTrigger)||(g_beDir<0 && ask<=g_beTrigger)) BreakEvenAll();
  }

//==================================================================
//  LIVE POSITION SL  (draggable after a trade is entered)
//==================================================================
// Return the shared SL of matching open positions; cnt = how many.
double PositionsSL(int &cnt)
  {
   cnt=0; double sl=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      if(cnt==0) sl=PositionGetDouble(POSITION_SL);
      cnt++;
     }
   return sl;
  }

// Entry price & direction of the live position(s) for this symbol. Returns false if flat.
bool PositionsEntry(double &entry,int &dir)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      entry=PositionGetDouble(POSITION_PRICE_OPEN);
      dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?+1:-1;
      return true;
     }
   return false;
  }

// Re-pin every visible line label to its line's current pixel position (after pan/zoom).
// Lightweight: only repositions existing labels - does NOT rebuild lines (that's RedrawTargets'
// job on ticks). Calling the full rebuild here caused double-redraw flicker during fast moves.
void RefreshLabels()
  {
   if(!g_active) return;
   if(ObjectFind(0,LN_MSL)  >=0) SetLineText(TX_SL,LinePrice(LN_MSL),"SL",COL_LINE_SL);
   if(ObjectFind(0,LN_SL)   >=0 && g_execMode)
      SetLineText(TX_SL,LinePrice(LN_SL),StringFormat("SL  %.1f %s",g_slSetPips,UnitLbl()),COL_LINE_SL);
   if(ObjectFind(0,LN_EFILL)>=0) SetLineText(TX_EF,LinePrice(LN_EFILL),"Entry",EntryLineColour());
   if(ObjectFind(0,LN_BE)   >=0) SetLineText(TX_BE,LinePrice(LN_BE),"BE",COL_LINE_BE);
   if(ObjectFind(0,LN_TP+"0")>=0)SetLineText(TX_TP,LinePrice(LN_TP+"0"),"TP",COL_LINE_TP);
   for(int i=0;i<TS_MAX;i++)
      if(ObjectFind(0,TsName(i))>=0)
         SetLineText(TsTxt(i),LinePrice(TsName(i)),TsLbl(i),g_tsFired[i]?COL_LINE_TSD:COL_LINE_TS);
   for(int i=0;i<PC_MAX;i++)
      if(ObjectFind(0,PcName(i))>=0)
         SetLineText(PcTxt(i),LinePrice(PcName(i)),PcLineLbl(i),g_pcFired[i]?COL_LINE_TSD:COL_LINE_PC);
  }

// v8.87 (Nestor, 2 Oct 2026: "when i move my SL manually ... the EA line stays put [while] the actual SL and TP
// lines from MT5 move ... it looks like there are 2 SL and 2 TPs"). The EA's SL line only followed the trade when
// the EA itself moved the stop (a drag on its line, break-even, trailing); moved any other way - MT5's own
// trade-level lines, the order window, the phone app - it stayed behind. The TP line followed, but only on the
// next price tick. Now both follow the trade's REAL stop and target whenever those change, from anywhere: called
// on MT5's trade event (instant), every second from the timer (quiet market, EA switched off) and every tick.
// A line moves only when the real value has CHANGED since the EA last saw it - so your own drag on the EA's line
// is never pulled back mid-drag (the trade's stop does not change until you let go). No stop: the SL line sits
// on the entry, as when it is first drawn.
bool SyncPositionLines()
  {
   double sl=0, tp=0, pe=0; bool any=false;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      sl=PositionGetDouble(POSITION_SL); tp=ShownTP(tk,PositionGetDouble(POSITION_TP)); pe=PositionGetDouble(POSITION_PRICE_OPEN);   // v9.16: the aim
      any=true; break;
     }
   if(!any){ g_seenSL=-1.0; g_seenTP=-1.0; return false; }
   bool moved=false;
   double half=g_point*0.5;
   if(MathAbs(sl-g_seenSL)>half)
     {
      g_seenSL=sl;
      double at=(sl>0) ? sl : pe;
      if(ObjectFind(0,LN_MSL)>=0 && MathAbs(LinePrice(LN_MSL)-at)>half)
        { ObjectSetDouble(0,LN_MSL,OBJPROP_PRICE,at); SetLineText(TX_SL,at,"SL",COL_LINE_SL); moved=true; }
     }
   if(MathAbs(tp-g_seenTP)>half)
     {
      g_seenTP=tp;
      if(tp>0 && ObjectFind(0,LN_TP+"0")>=0 && MathAbs(LinePrice(LN_TP+"0")-tp)>half)
        { ObjectSetDouble(0,LN_TP+"0",OBJPROP_PRICE,tp); SetLineText(TX_TP,tp,"TP",COL_LINE_TP); moved=true; }
     }
   return moved;
  }

// Maintain the live-position lines (SL draggable, entry fixed, BE draggable) from state.
void UpdateManageLine()
  {
   int cnt; double sl=PositionsSL(cnt);
   static bool s_riskPurged=false;
   if(cnt>0)
     {
      s_riskPurged=false;
      CaptureEntryRisk();     // stamp the entry stop before anything can drag it
      double pe; int pd; PositionsEntry(pe,pd);
      EnsureTrailLines(pe,pd);   // idempotent: also covers attaching mid-trade
      EnsurePcLines(pe,pd);      // v8.87 partial closes, the same way
      // draggable SL
      if(ObjectFind(0,LN_MSL)<0)
         EnsureHLine(LN_MSL,(sl>0?sl:pe),COL_LINE_SL,STYLE_SOLID,true);
      SetLineText(TX_SL,LinePrice(LN_MSL),"SL",COL_LINE_SL);
      // fixed grey entry line, now labelled like SL/TP/BE. TX_EF was already declared and
      // cleaned up on close; only the SetLineText call was missing, so no label ever appeared.
      if(ObjectFind(0,LN_EFILL)<0) EnsureHLine(LN_EFILL,pe,EntryLineColour(),STYLE_SOLID,false);
      SetLineText(TX_EF,LinePrice(LN_EFILL),"Entry",EntryLineColour());
      // green TP line at the position's broker TP (draggable), if one is set
      double ptp=0;
      for(int i=PositionsTotal()-1;i>=0;i--)
        {
         ulong tk=PositionGetTicket(i);
         if(!PositionSelectByTicket(tk)) continue;
         if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
         ptp=ShownTP(tk,PositionGetDouble(POSITION_TP)); break;   // v9.16: the aim
        }
      if(ptp>0)
        {
         if(ObjectFind(0,LN_TP+"0")<0) EnsureHLine(LN_TP+"0",ptp,COL_LINE_TP,STYLE_SOLID,true);
         else if(g_execMode && MathAbs(LinePrice(LN_TP+"0")-ptp)>g_point) ObjectSetDouble(0,LN_TP+"0",OBJPROP_PRICE,ptp);   // the preview shares this line
         SetLineText(TX_TP,LinePrice(LN_TP+"0"),"TP",COL_LINE_TP);
        }
      // The same ownership rule the flat branch below already states: while exec mode is armed
      // RedrawTargets owns the TP preview line. Deleting it here started a create/delete fight
      // that ran EVERY TICK on an open position with no broker TP - RedrawTargets makes the line
      // at OnTick 4078, this deleted it at 4079, repeat. Only clear it when nothing else is
      // drawing it; in exec mode you should still see the target you are setting up.
      else if(!g_execMode) { ObjectDelete(0,LN_TP+"0"); ObjectDelete(0,TX_TP); }
      SyncPositionLines();       // v8.87: SL / TP lines on the trade's real stop and target
      // draggable BE line (only if armed)
      if(g_useBE && g_beArmed)
        {
         if(ObjectFind(0,LN_BE)<0) EnsureHLine(LN_BE,g_beTrigger,COL_LINE_BE,STYLE_SOLID,true);
         SetLineText(TX_BE,LinePrice(LN_BE),"BE",COL_LINE_BE);
        }
     }
   else
     {
      if(!s_riskPurged){ PurgeEntryRisk(); PurgeTrailState(); PurgePcState(); s_riskPurged=true; }   // flat: clear them once
      HideTrailLines();          // also resets the fired flags for the next trade
      HidePcLines();
      ObjectDelete(0,LN_MSL);
      ObjectDelete(0,LN_EFILL);ObjectDelete(0,TX_EF);
      ObjectDelete(0,LN_BE);   ObjectDelete(0,TX_BE);
      g_beArmed=false;
      // When exec mode is armed, RedrawTargets owns the SL/TP preview lines + labels -
      // do NOT delete them here or they flicker (delete/recreate fight every tick).
      if(!g_execMode)
        {
         ObjectDelete(0,TX_SL);
         ObjectDelete(0,LN_TP+"0"); ObjectDelete(0,TX_TP);
        }
     }
   // Outside the if/else on purpose: this runs from OnTick and OnTimer with no BuildPanel behind
   // it, and it is the path that creates the trailing, SL, entry-fill, TP and BE lines. Every
   // other creator (ToggleExecMode, SwitchOrderKind, the panel handlers) already calls BuildPanel
   // straight after, which consumes the flag there. Costs nothing on the ticks that create
   // nothing.
   if(g_panelRelayer) BuildPanel();
  }

// Apply a dragged SL to every matching open position, then resync the line.
void ModifyPositionsSL(double newSL)
  {
   newSL=NormalizeDouble(newSL,g_digits);
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      double tp=PositionGetDouble(POSITION_TP);
      if(!trade.PositionModify(tk,newSL,tp))
         Warn(StringFormat("Could not move SL on #%I64u (%d - %s). Too close to price?",
                           tk,trade.ResultRetcode(),trade.ResultRetcodeDescription()));
     }
   // snap the line back to whatever the broker actually accepted
   int cnt; double sl=PositionsSL(cnt);
   if(sl>0 && ObjectFind(0,LN_MSL)>=0) ObjectSetDouble(0,LN_MSL,OBJPROP_PRICE,sl);
   ChartRedraw();
  }

// Apply a dragged TP to every matching open position; returns true if a position was found.
bool ModifyPositionsTP(double newTP)
  {
   newTP=NormalizeDouble(newTP,g_digits);
   bool found=false;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      found=true;
      double slv=PositionGetDouble(POSITION_SL);
      int td=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1;
      double btp=newTP;   // v9.17: MT5's TP exactly where it was let go, and aimed there
      if(!trade.PositionModify(tk,slv,btp))
         Warn(StringFormat("Could not move TP on #%I64u (broker rejected - too close to price?).",tk));
      else { GlobalVariableSet(AimKey(tk),newTP); AimSetB(tk,btp); }
     }
   return found;
  }

//==================================================================
//  PANEL
//==================================================================
void mkRect(string n,int x,int y,int w,int h,color bg,color border)
  {
   if(g_clipOn)
     {
      // Scrolling body (v8.80): cut to the visible window; with nothing of it showing it is not drawn.
      int yy=y-g_scrollY, a=(yy>g_clipTop)?yy:g_clipTop, b=(yy+h<g_clipBot)?yy+h:g_clipBot;
      if(b<=a){ ObjectDelete(0,n); return; }
      y=a; h=b-a;
     }
   x=_s(x); y=_s(y); w=_s(w); h=_s(h);
   ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,n,OBJPROP_COLOR,border);
   ObjectSetInteger(0,n,OBJPROP_BACK,false);
   // Click priority, NOT draw order: MQL5 defines OBJPROP_ZORDER as the priority for receiving
   // CHARTEVENT_CLICK, so this is what makes the panel take a click landing on it rather than the
   // line running underneath. What keeps it drawn on top is g_panelRelayer (see EnsureHLine).
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
void mkLabel(string n,int x,int y,string text,color clr,int fs)
  {
   if(g_clipOn)
     {
      // A row shows whole or not at all. Judged on the row's full control band (a label sits at
      // ry+6, its box spans ry+2..ry+25), so a label never outlives the box beside it.
      int yy=y-g_scrollY;
      if(yy-4<g_clipTop || yy+19>g_clipBot){ ObjectDelete(0,n); return; }
      y=yy;
     }
   x=_s(x); y=_s(y);
   ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString (0,n,OBJPROP_TEXT,text);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
   ObjectSetString (0,n,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
// v8.80: a label whose RIGHT edge sits at xr - values lined up with the control column.
void mkLabelR(string n,int xr,int y,string text,color clr,int fs)
  {
   if(g_clipOn)
     {
      int yy=y-g_scrollY;
      if(yy-4<g_clipTop || yy+19>g_clipBot){ ObjectDelete(0,n); return; }
      y=yy;
     }
   xr=_s(xr); y=_s(y);
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,xr); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString (0,n,OBJPROP_TEXT,text);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
   ObjectSetString (0,n,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
// Frameless clickable title-bar icon (a centered label - no button frame).
void mkIcon(string n,int cx,int cy,string glyph,color clr,int fs,string font)
  {
   cx=_s(cx); cy=_s(cy);
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_CENTER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,cx); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,cy-2);
   ObjectSetString (0,n,OBJPROP_TEXT,glyph);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
   ObjectSetString (0,n,OBJPROP_FONT,font);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
// Title-bar icon with a subtle box behind it. The box is a flat rectangle whose border
// colour equals its fill, so there is NO bright button edge; the glyph label on top is clickable.
void mkIconBtn(string n,int cx,int cy,string glyph,color fg,int fs,string font,color boxbg=COL_PANEL_BTN)
  {
   // Box centre is derived from the SAME scaled centre the glyph uses, so the two never drift
   // apart at fractional DPI (width/height = 2*half, so the centre lands exactly on scx/scy).
   int scx=_s(cx), scy=_s(cy), hw=_s(10), hh=_s(9);
   string b=n+"_BX";
   if(ObjectFind(0,b)<0) ObjectCreate(0,b,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,b,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,b,OBJPROP_XDISTANCE,scx-hw); ObjectSetInteger(0,b,OBJPROP_YDISTANCE,scy-hh);
   ObjectSetInteger(0,b,OBJPROP_XSIZE,hw*2);       ObjectSetInteger(0,b,OBJPROP_YSIZE,hh*2);
   ObjectSetInteger(0,b,OBJPROP_BGCOLOR,boxbg);
   ObjectSetInteger(0,b,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,b,OBJPROP_COLOR,boxbg);
   ObjectSetInteger(0,b,OBJPROP_BACK,false);
   ObjectSetInteger(0,b,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,b,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,b,OBJPROP_HIDDEN,true);
   mkIcon(n,cx,cy,glyph,fg,fs,font);
  }
// Label anchored to the BOTTOM-RIGHT corner of the chart (x,y are insets from that corner).
void mkLabelBR(string n,int x,int y,string text,color clr,int fs)
  {
   x=_s(x); y=_s(y);
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_RIGHT_LOWER);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_RIGHT_LOWER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString (0,n,OBJPROP_TEXT,text);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
   ObjectSetString (0,n,OBJPROP_FONT,"Consolas");
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
// Label anchored to the BOTTOM-LEFT corner of the chart (x,y are insets from that corner).
void mkLabelBL(string n,int x,int y,string text,color clr,int fs)
  {
   x=_s(x); y=_s(y);
   if(ObjectFind(0,n)<0) ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_LOWER);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString (0,n,OBJPROP_TEXT,text);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
   ObjectSetString (0,n,OBJPROP_FONT,"Consolas");
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
void mkButton(string n,int x,int y,int w,int h,string text,color bg,color tx)
  {
   if(g_clipOn){ int yy=y-g_scrollY; if(yy<g_clipTop || yy+h>g_clipBot){ ObjectDelete(0,n); return; } y=yy; }
   x=_s(x); y=_s(y); w=_s(w); h=_s(h);
   ObjectCreate(0,n,OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetString (0,n,OBJPROP_TEXT,text);
   ObjectSetInteger(0,n,OBJPROP_COLOR,tx);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,8);
   ObjectSetString (0,n,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,n,OBJPROP_STATE,false);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }
void mkEdit(string n,int x,int y,int w,int h,string text)
  {
   if(g_clipOn){ int yy=y-g_scrollY; if(yy<g_clipTop || yy+h>g_clipBot){ ObjectDelete(0,n); return; } y=yy; }
   x=_s(x); y=_s(y); w=_s(w); h=_s(h);
   ObjectCreate(0,n,OBJ_EDIT,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetString (0,n,OBJPROP_TEXT,text);
   ObjectSetInteger(0,n,OBJPROP_COLOR,COL_PANEL_NUMX);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,COL_PANEL_NUMB);
   ObjectSetString (0,n,OBJPROP_FONT,"Lucida Console");   // monospace numerals (ships on all Windows)
   ObjectSetInteger(0,n,OBJPROP_ALIGN,ALIGN_CENTER);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,n,OBJPROP_READONLY,false);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);   // click priority over a line underneath (see mkRect)
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
  }

// Section header: small accent label with a thin divider underline.
void mkHeader(string n,int x,int y,int w,string text)
  {
   mkLabel(n,x+12,y,text,COL_HEADER,8);
   mkRect (n+"_DIV",x+12,y+16,w-24,1,COL_DIV,COL_DIV);
  }

//==================================================================
//  CHART SCALE LOCK
//  Frames the chart like TradingView: takes the visible candle high/low,
//  pads each side by g_scalePadPips, and pins the scale (Scale Fix on,
//  auto-scroll off). Locking the scale also STOPS MT5 auto-rescaling, so
//  the chart no longer jumps mid-session. Re-applied only when the scale
//  gets reset (e.g. you double-click the axis) — never on a timer.
//==================================================================
void ApplyScaleLock()
  {
   if(!g_scaleLock) return;
   int first=(int)ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR);
   int vis  =(int)ChartGetInteger(0,CHART_VISIBLE_BARS);
   if(first<0 || vis<=0) return;                 // chart not ready yet
   double hi=-DBL_MAX, lo=DBL_MAX;
   for(int i=0;i<vis;i++)
     {
      int sh=first-i; if(sh<0) break;
      double h=iHigh(_Symbol,_Period,sh), l=iLow(_Symbol,_Period,sh);
      if(h>hi) hi=h; if(l<lo) lo=l;
     }
   if(hi<=lo) return;
   double off=g_scalePadPips*g_pip;              // pips -> price, per-symbol pip size
   ChartSetInteger(0,CHART_SCALEFIX,true);
   ChartSetDouble (0,CHART_FIXED_MAX,hi+off);
   ChartSetDouble (0,CHART_FIXED_MIN,lo-off);
   ChartSetInteger(0,CHART_AUTOSCROLL,false);
   ChartRedraw();
  }
void ReleaseScaleLock()
  {
   ChartSetInteger(0,CHART_SCALEFIX,false);       // back to MT5 auto-scaling
   ChartSetInteger(0,CHART_AUTOSCROLL,true);
   ChartRedraw();
  }
//==================================================================
//  PANEL LAYOUT + SCROLLING  (v8.80)
//  Card heights live here and nowhere else, so the scrolling window knows the whole layout before
//  anything is drawn. Order: 0 ORDER, 1 RISK & STOPS, 2 TAKE PROFIT, 3 BREAK-EVEN, 4 TRAILING STOPS,
//  5 PARTIAL CLOSES (v8.87), 6 DAILY LIMIT, 7 CHART SCALE, 8 TRADE COPIER, 9 SESSION TERMINAL SYNC.
//==================================================================
int PanelCardRows(int k)
  {
   switch(k)
     {
      case 0: return 2;                                                        // order type, execution key
      case 1: return 4;                                                        // type, amount, min SL, max SL
      case 2: return 2;                                                        // target by, take profit
      case 3: return 2;                                                        // offset unit, BE offset
      case 4: return ((g_tsCount>0)?1:0)+g_tsCount+((g_tsCount<TS_MAX)?1:0);   // unit, steps, Add
      case 5: return g_pcCount+((g_pcCount<PC_MAX)?1:0);                       // steps, Add
      case 6: return 2;                                                        // max trades, reset line
      case 7: return 1;                                                        // padding
      case 8: return CopierRows();                                             // role + the copier's rows
      case 9: return 2;                                                        // status, App trading (v9.02)
     }
   return 1;
  }
int PanelCardH(int k){ return 31+27*PanelCardRows(k); }
void PanelStopAdd(int v){ int n=ArraySize(g_stops); ArrayResize(g_stops,n+1); g_stops[n]=v; }

// How tall the visible window is and how far it can scroll. By default it ends after BREAK-EVEN -
// order, risk, target and break-even are what you touch during a trade (Nestor's own screenshot) -
// and it never runs past the bottom of the chart. It scrolls a CARD at a time, so its top edge
// always sits on a card - or, inside a card taller than the window, on a row, so nothing is ever out
// of reach; the last stop is the first from which everything below fits.
void PanelLayout()
  {
   int off=0;
   for(int k=0;k<PANEL_CARDS;k++){ g_cardOff[k]=off; off+=PanelCardH(k)+6; }
   g_contentH=6+off;                                   // 6px above the first card, each card leaves 6 below
   int want=(InpPanelBodyH>0) ? InpPanelBodyH : 6+g_cardOff[4];
   long chH=ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
   int room=(int)MathFloor((double)chH/g_ui)-PY-34-8;
   if(room>=120 && want>room) want=room;
   if(want<120) want=120;
   g_viewH=(want<g_contentH) ? want : g_contentH;
   ArrayResize(g_stops,0);
   for(int k=0;k<PANEL_CARDS;k++)
     {
      PanelStopAdd(g_cardOff[k]);
      if(PanelCardH(k)>g_viewH-12)
         for(int j=0;j<PanelCardRows(k);j++) PanelStopAdd(g_cardOff[k]+23+27*j);   // row j's band starts 2px below the top
     }
   // The last stop is exact: the last card's bottom on the window's bottom, so scrolling to the end never
   // leaves empty space and the panel never changes height (Nestor disliked it shrinking at the end). Every
   // stop before it is a card top, or a row inside a tall card.
   int endAt=g_contentH-g_viewH;
   int ns=ArraySize(g_stops);
   if(endAt>0)
     {
      int keep=0;
      while(keep<ns && g_stops[keep]<endAt) keep++;
      ArrayResize(g_stops,keep);
      PanelStopAdd(endAt);
      ns=keep+1;
     }
   g_scrollMax=0;
   while(g_scrollMax<ns-1 && g_stops[g_scrollMax]+g_viewH<g_contentH) g_scrollMax++;
   if(g_panelScroll>g_scrollMax) g_panelScroll=g_scrollMax;
   if(g_panelScroll<0) g_panelScroll=0;
  }

void PanelScrollTo(int k)
  {
   if(k<0) k=0;
   if(k>g_scrollMax) k=g_scrollMax;
   if(k==g_panelScroll) return;
   g_panelScroll=k;
   BuildPanel();
  }

// The mouse and the panel. While the cursor is on the panel the chart's own mouse scrolling is off
// (CHART_MOUSE_SCROLL), so the wheel scrolls the PANEL and the chart holds still; it comes back on the
// moment the cursor leaves. The scroll bar: click above or below the thumb for a card up or down, or
// drag the thumb. Returns true when the event was the scroll bar's.
int  g_mouseScrollSet=-1;    // what CHART_MOUSE_SCROLL was last set to (-1 = not set yet)
bool g_thumbDrag=false, g_panelBtnPrev=false;
int  g_dragY0=0, g_dragIdx0=0;
bool PanelMouse(int x,int y,bool down)
  {
   bool over=(g_panelOpen && OverPanel(x,y));
   int  want=(over || g_thumbDrag) ? 0 : 1;
   if(want!=g_mouseScrollSet){ ChartSetInteger(0,CHART_MOUSE_SCROLL,want==1); g_mouseScrollSet=want; }
   bool used=false;
   if(g_panelOpen && g_scrollMax>0 && g_trackH>0)
     {
      int dx=(int)MathRound(x/g_ui), dy=(int)MathRound(y/g_ui);     // back to design pixels
      bool onTrack=(dx>=PX+PWID-12 && dx<=PX+PWID && dy>=g_trackTop && dy<=g_trackTop+g_trackH);
      if(down && !g_panelBtnPrev && onTrack)
        {
         if(dy>=g_thumbTop && dy<=g_thumbTop+g_thumbH){ g_thumbDrag=true; g_dragY0=dy; g_dragIdx0=g_panelScroll; }
         else PanelScrollTo(g_panelScroll+((dy<g_thumbTop)?-1:1));
         used=true;
        }
      else if(down && g_thumbDrag)
        {
         double span=(double)(g_trackH-g_thumbH);
         if(span>0 && g_stops[g_scrollMax]>0)
           {
            double off=g_stops[g_dragIdx0]+(dy-g_dragY0)/span*g_stops[g_scrollMax];
            int best=0; double bd=DBL_MAX;
            for(int k=0;k<=g_scrollMax;k++){ double d=MathAbs(g_stops[k]-off); if(d<bd){ bd=d; best=k; } }
            PanelScrollTo(best);
           }
         used=true;
        }
     }
   if(!down) g_thumbDrag=false;
   g_panelBtnPrev=down;
   return used;
  }

void BuildPanel()
  {
   // Deleting and recreating ~53 objects on every keystroke is what makes the panel flash:
   // the terminal repaints on its own schedule and can catch the moment where they are gone.
   // Rebuild in place instead, and only wipe when the layout genuinely changes shape.
   static bool s_built   = false;
   static bool s_wasOpen = false;
   // A chart line was created since the last rebuild, so it now sits after the panel in the object
   // list and draws over it. Wiping is the only way back on top - ObjectCreate on a name that
   // already exists is a no-op, so rebuilding in place leaves every panel object exactly where it
   // was. Only on actual line CREATION, a handful of times per trade, so this does not bring back
   // the flashing that the in-place rebuild was written to stop.
   //
   // Held to one every 500ms as insurance. Creation is rare by design, but a path that created and
   // deleted the same line on alternate ticks would rebuild this panel sixty times a second - the
   // precise failure the in-place rebuild exists to prevent. One such path existed (the TP preview
   // fight in UpdateManageLine, fixed) and this caps any other. Open/close is not rate-limited:
   // that is a direct response to a click and has to be instant.
   static uint s_lastRelay = 0;
   uint  _now  = GetTickCount();
   bool  relay = g_panelRelayer && (_now - s_lastRelay) > 500;   // uint subtraction wraps correctly
   // Only a relayer that FIRES is spent. One the floor turns down stays raised so the next
   // UpdateManageLine tries again - otherwise adding T1 and T2 inside half a second loses the
   // second one's rebuild entirely, and that step draws over the panel until something unrelated
   // triggers a wipe. Holding the flag costs an in-place rebuild per tick for the rest of the
   // window, which is the cheap path this panel already takes on every keystroke.
   if(relay) { s_lastRelay = _now; g_panelRelayer = false; }
   if(!s_built || s_wasOpen != g_panelOpen || relay) DeleteByPrefix(PP);
   s_built   = true;
   s_wasOpen = g_panelOpen;
   int x=PX, y=PY, w=PWID;
   // v8.85 (Nestor, 30 Sep: "why isnt the panels below filling up all the space ... like the title row does?"): the
   // cards run the panel's full width, as the title bar does; the gaps between them still show the body. Their text
   // starts 12 in, level with the title's. (mX was 8.)
   int titleH=34, mX=0, padX=12, padR=20;   // text 12 in from the left; controls end 20 in from the right
   int cardX=x+mX, cardW=w-2*mX;
   int labelX=cardX+padX;
   int Rend=cardX+cardW-padR;
   int BW=90, CH=23, GAP=7, ROWH=27;
   // Header-row toggles: shorter than a body control so they sit inside the 23px band
   // above the first row, centred on the section title rather than overlapping it.
   int HCH=18, HDY=3;
   int box1=Rend-BW;               // rightmost control box
   int box2=Rend-2*BW-GAP;         // left box of a two-box row

   // ---- Title bar ----
   mkRect (PP+"TITLE",x,y,w,titleH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkRect (PP+"TLINE",x,y+titleH-1,w,1,COL_PANEL_LINE,COL_PANEL_LINE);
   PanelTitle(x+12,y+17,w-124-8-12);   // v8.85: the account ("FTMO 70K · LEAD"), up to the ON/OFF button; y = its middle
   // Master switch, left of the reframe arrow. It governs the EA, the take-profit, the BE
   // line and the scale lock together - the cards no longer carry their own toggles, so this
   // is the only ON/OFF on the panel and it stays reachable while collapsed.
   // Same box as the three icon buttons beside it: COL_PANEL_BTN fill, 18px tall, and the
   // border set to the fill colour so the OBJ_BUTTON bevel (light top-left, dark
   // bottom-right) has nothing to shade. State reads from the word - green ON, red OFF.
   // x is the LEFT edge here, but mkIconBtn takes a CENTRE and draws +/-10 around it. So the
   // icon boxes span w-74..w-54, w-50..w-30, w-26..w-6 - 4px apart. Ending the master at
   // w-78 gives it the same 4px gap: w-78-46 = w-124.
   mkButton(PP+"MASTER",x+w-124,y+8,46,18,g_active?"ON":"OFF",
            COL_PANEL_BTN,g_active?COL_PANEL_ACC:COL_PANEL_X);
   ObjectSetInteger(0,PP+"MASTER",OBJPROP_BORDER_COLOR,COL_PANEL_BTN);
   ObjectSetString(0,PP+"MASTER",OBJPROP_TOOLTIP,"EA On/Off");
   mkIconBtn(PP+"SCREFRAME",x+w-64,y+17,ShortToString(0x27F3),COL_PANEL_ICON,12,"Segoe UI Symbol");
   ObjectSetString(0,PP+"SCREFRAME",OBJPROP_TOOLTIP,"Rescale chart now");
   mkIconBtn(PP+"TOGGLE",x+w-40,y+17,g_panelOpen?ShortToString(0x2212):"+",COL_PANEL_ICON,12,"Segoe UI Symbol");
   // Follows the state, so it never offers to do what it just did.
   ObjectSetString(0,PP+"TOGGLE",OBJPROP_TOOLTIP,g_panelOpen?"Collapse panel":"Expand panel");
   mkIconBtn(PP+"QUIT",x+w-16,y+17,ShortToString(0x00D7),COL_PANEL_X,12,"Segoe UI Symbol",COL_PANEL_XBG);
   // Names the real consequence: this detaches the EA, it does not just close the panel.
   ObjectSetString(0,PP+"QUIT",OBJPROP_TOOLTIP,"Remove EA from chart (settings are saved)");

   if(!g_panelOpen){ g_panelH=titleH; DrawHint(); ChartRedraw(); return; }

   // ---- Scrolling body (v8.80) ----
   // The body is a window onto the cards: by default down to the end of BREAK-EVEN, the rest
   // scrolled into view with the mouse wheel over the panel or the bar on its right edge. The
   // layout comes from PanelCardH before anything is drawn, so the background is created at its
   // final height straight away (resizing it on every rebuild is what once made the panel flicker).
   // MT5 objects cannot be half drawn: the mk* helpers cut a card to the window and hide any row
   // that does not fully fit, and the window moves a card at a time.
   PanelLayout();
   int showH=g_viewH;                  // one height, scrolled or not (the last stop is exact - see PanelLayout)
   int bTop=y+titleH;
   mkRect(PP+"BODY",x,bTop,w,showH,COL_PANEL_BG,COL_PANEL_BG);
   g_clipOn=true; g_clipTop=bTop; g_clipBot=bTop+showH; g_scrollY=g_stops[g_panelScroll];

   int cy=bTop+6, cardH, ry;

   // ===== ORDER =====
   cardH=PanelCardH(0);  // Order type, Execution key (on/off lives on the title bar)
   mkRect (PP+"C_ORD",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_ORD",labelX,cy+7,"ORDER",COL_PANEL_SECT,8);
   ry=cy+23;
   mkLabel (PP+"L_OK",labelX,ry+6,"Order type",COL_PANEL_LBL,8);
   mkButton(PP+"ORDKIND",box1,ry+2,BW,CH,OrderKindText(),COL_PANEL_BTN,COL_PANEL_BTX);
   ry+=ROWH;
   mkLabel (PP+"L_EXEC",labelX,ry+6,"Execution key",COL_PANEL_LBL,8);
   mkButton(PP+"EXECKEY",box1,ry+2,BW,CH,g_awaitKey?"...":("Key "+g_execKeyChar),g_awaitKey?COL_PANEL_WARN:COL_PANEL_BTN,g_awaitKey?COL_PANEL_ACCX:COL_PANEL_BTX);
   cy+=cardH+6;

   // ===== RISK & STOPS =====
   cardH=PanelCardH(1);   // four rows: risk type, risk value, min SL, max SL
   mkRect (PP+"C_RSK",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_RSK",labelX,cy+7,"RISK & STOPS",COL_PANEL_SECT,8);
   ry=cy+23;
   // Selector on its own line, above the value it governs - the same order the BREAK-EVEN
   // card uses for its offset unit. The value row keeps the rightmost box, so every edit
   // field down the panel still lines up.
   mkLabel (PP+"L_RMT",labelX,ry+6,"Type",COL_PANEL_LBL,8);
   mkButton(PP+"RISKMODE",box1,ry+2,BW,CH,RiskModeText(),COL_PANEL_BTN,COL_PANEL_BTX);
   ry+=ROWH;
   mkLabel (PP+"L_RM",labelX,ry+6,"Amount",COL_PANEL_LBL,8);
   mkEdit  (PP+"RISKVAL",box1,ry+2,BW,CH,Fmt(RiskValGet(),2));
   ry+=ROWH;
   mkLabel (PP+"L_MIN",labelX,ry+6,(UnitLbl()=="pips")?"Min SL":("Min SL "+UnitLbl()),COL_PANEL_LBL,8);
   ObjectSetString(0,PP+"L_MIN",OBJPROP_TOOLTIP,UnitTip());
   mkEdit  (PP+"MINSL",box1,ry+2,BW,CH,Fmt(g_minSL,1));
   ry+=ROWH;
   mkLabel (PP+"L_MAX",labelX,ry+6,(UnitLbl()=="pips")?"Max SL":("Max SL "+UnitLbl()),COL_PANEL_LBL,8);
   ObjectSetString(0,PP+"L_MAX",OBJPROP_TOOLTIP,UnitTip());
   mkEdit  (PP+"MAXSL",box1,ry+2,BW,CH,Fmt(g_maxSL,1));
   cy+=cardH+6;

   // ===== TAKE PROFIT =====
   cardH=PanelCardH(2);
   mkRect (PP+"C_TP",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_TP",labelX,cy+7,"TAKE PROFIT",COL_PANEL_SECT,8);
   ry=cy+23;
   mkLabel (PP+"L_TPM",labelX,ry+6,"Target by",COL_PANEL_LBL,8);
   mkButton(PP+"TPMODE",box1,ry+2,BW,CH,(g_tpMode==TP_BY_RR)?"R":UnitBtn(),COL_PANEL_BTN,COL_PANEL_BTX);
   if(g_tpMode!=TP_BY_RR) ObjectSetString(0,PP+"TPMODE",OBJPROP_TOOLTIP,UnitTip());
   ry+=ROWH;
   mkLabel (PP+"L_TP",labelX,ry+6,"Take profit",COL_PANEL_LBL,8);
   mkEdit  (PP+"TPVAL0",box1,ry+2,BW,CH,Fmt(g_tpVal[0],2));
   cy+=cardH+6;

   // ===== BREAK-EVEN =====
   cardH=PanelCardH(3);   // offset unit, offset value (on/off lives on the title bar)
   mkRect (PP+"C_BE",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_BE",labelX,cy+7,"BREAK-EVEN",COL_PANEL_SECT,8);
   ry=cy+23;
   // Unit first: it decides what the offset value below MEANS, so reading top-down gives
   // the unit before the number. The button carries the unit, so the label below does not
   // repeat it in brackets.
   mkLabel (PP+"L_BEM",labelX,ry+6,"Offset unit",COL_PANEL_LBL,8);
   mkButton(PP+"BEOMODE",box1,ry+2,BW,CH,(g_beOffMode==BEOFF_BY_RR)?"R":UnitBtn(),COL_PANEL_BTN,COL_PANEL_BTX);
   if(g_beOffMode!=BEOFF_BY_RR) ObjectSetString(0,PP+"BEOMODE",OBJPROP_TOOLTIP,UnitTip());
   ry+=ROWH;
   // On/off beside the value it switches, exactly as the Take profit row does.
   mkLabel (PP+"L_BEO",labelX,ry+6,"BE offset",COL_PANEL_LBL,8);
   mkEdit  (PP+"BEOFF",box1,ry+2,BW,CH,Fmt(g_beOffset,g_beOffMode==BEOFF_BY_RR?2:1));
   cy+=cardH+6;

   // ===== TRAILING STOPS =====
   // With no steps the card collapses to its title and a single Add T1 button - the unit
   // selector governs numbers that do not exist yet, so showing it would only raise the
   // question of whether trailing is on. Delete rides on the last step's own row, so the Add
   // row disappears entirely at the ceiling rather than lingering to hold one button.
   cardH=PanelCardH(4);
   mkRect (PP+"C_TS",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_TS",labelX,cy+7,"TRAILING STOPS",COL_PANEL_SECT,8);
   ry=cy+23;
   // Unit first for the same reason as BE: it decides what the numbers below MEAN.
   if(g_tsCount>0)
     {
      mkLabel (PP+"L_TSU",labelX,ry+6,"Move to unit",COL_PANEL_LBL,8);
      mkButton(PP+"TSUNIT",box1,ry+2,BW,CH,(g_tsUnit==BEOFF_BY_RR)?"R":UnitBtn(),COL_PANEL_BTN,COL_PANEL_BTX);
      if(g_tsUnit!=BEOFF_BY_RR) ObjectSetString(0,PP+"TSUNIT",OBJPROP_TOOLTIP,UnitTip());
      ry+=ROWH;
     }
   else
     { ObjectDelete(0,PP+"L_TSU"); ObjectDelete(0,PP+"TSUNIT"); }
   // One row per SHOWN step. The number is where the STOP goes, measured past entry - 0 is
   // break-even - not where the trigger sits; the trigger is the T1..T4 line you drag onto
   // structure. Rows beyond g_tsCount are not drawn at all, so the card is one row tall until
   // you ask for more.
   for(int i=0;i<g_tsCount;i++)
     {
      string sfx=IntegerToString(i);
      mkLabel(PP+"L_TS"+sfx,labelX,ry+6,TsLbl(i)+" moves to",COL_PANEL_LBL,8);
      // Delete sits on the row it removes, which is always the LAST step: dropping one from the
      // middle would renumber everything above it, and a fired T3 silently becoming T2 is not
      // something to do to a live trade.
      if(i==g_tsCount-1)
         mkButton(PP+"TSDEL",box2,ry+2,BW,CH,"Delete "+TsLbl(i),COL_PANEL_BTN,COL_PANEL_LBL);
      mkEdit (PP+"TSDEST"+sfx,box1,ry+2,BW,CH,Fmt(g_tsDest[i],g_tsUnit==BEOFF_BY_RR?2:1));
      ry+=ROWH;
     }
   // Names the step it will create, so the button says what you are about to get.
   if(g_tsCount<TS_MAX)
      mkButton(PP+"TSADD",box1,ry+2,BW,CH,"Add "+TsLbl(g_tsCount),COL_PANEL_BTN,COL_PANEL_BTX);
   // BuildPanel rebuilds IN PLACE and only wipes when the panel opens or closes (see the
   // DeleteByPrefix guard at the top), so anything it stops drawing would simply stay on screen.
   // Remove the rows and buttons this count does not use.
   for(int i=g_tsCount;i<TS_MAX;i++)
     {
      string dsfx=IntegerToString(i);
      ObjectDelete(0,PP+"L_TS"+dsfx);
      ObjectDelete(0,PP+"TSDEST"+dsfx);
     }
   if(g_tsCount<=0)      ObjectDelete(0,PP+"TSDEL");
   if(g_tsCount>=TS_MAX) ObjectDelete(0,PP+"TSADD");
   cy+=cardH+6;

   // ===== DAILY LIMIT =====
   // ===== PARTIAL CLOSES (v8.87) =====
   // The trailing card's shape: one row per shown step ("P1 closes %" and the share, Delete on the last
   // row), then Add. With no steps it is the title and Add P1. The P lines on the chart say where.
   cardH=PanelCardH(5);
   mkRect (PP+"C_PC",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_PC",labelX,cy+7,"PARTIAL CLOSES",COL_PANEL_SECT,8);
   ry=cy+23;
   for(int i=0;i<g_pcCount;i++)
     {
      string sfx=IntegerToString(i);
      mkLabel(PP+"L_PC"+sfx,labelX,ry+6,PcLbl(i)+" closes %",COL_PANEL_LBL,8);
      if(i==g_pcCount-1)
         mkButton(PP+"PCDEL",box2,ry+2,BW,CH,"Delete "+PcLbl(i),COL_PANEL_BTN,COL_PANEL_LBL);
      mkEdit (PP+"PCPCT"+sfx,box1,ry+2,BW,CH,Fmt(g_pcPct[i],0));
      ry+=ROWH;
     }
   if(g_pcCount<PC_MAX)
      mkButton(PP+"PCADD",box1,ry+2,BW,CH,"Add "+PcLbl(g_pcCount),COL_PANEL_BTN,COL_PANEL_BTX);
   for(int i=g_pcCount;i<PC_MAX;i++)
     {
      string dsfx=IntegerToString(i);
      ObjectDelete(0,PP+"L_PC"+dsfx);
      ObjectDelete(0,PP+"PCPCT"+dsfx);
     }
   if(g_pcCount<=0)      ObjectDelete(0,PP+"PCDEL");
   if(g_pcCount>=PC_MAX) ObjectDelete(0,PP+"PCADD");
   cy+=cardH+6;

   cardH=PanelCardH(6);   // two rows: Max trades, and the reset-timezone line
   mkRect (PP+"C_DL",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_DL",labelX,cy+7,"DAILY LIMIT",COL_PANEL_SECT,8);
   ry=cy+23;
   mkLabel (PP+"L_DL",labelX,ry+6,"Max trades",COL_PANEL_LBL,8);
   ObjectSetString(0,PP+"L_DL",OBJPROP_TOOLTIP,(g_ruDayTrades>0) ? "Trades today on this account, every symbol together, and the most you allow. Change it in Session Terminal: Settings, Accounts." : "Max trades a day on "+_Symbol+". Each chart counts its own symbol, so another symbol's trades don't use these up. 0 = no limit.");
   {
      bool _acc  =(g_ruDayTrades>0);                                      // v9.28: the account's own, set in Session Terminal
      int  _cap  =_acc ? g_ruDayTrades : g_maxTradesDay, _cnt=_acc ? g_ruDayCnt : g_tradesToday;
      bool _dmax =(_cap>0 && _cnt>=_cap);                                 // reached
      bool _dlock=_acc || (_cap>0 && _cnt>=1);                            // frozen after first trade
      string _dtext=_dlock ? (IntegerToString(_cnt)+" : "+IntegerToString(_cap)) : IntegerToString(_cap);
      mkEdit(PP+"MAXTRD",box1,ry+2,BW,CH,_dtext);
      // Set both ways round: without the delete-all, a property left unset simply keeps
      // whatever it was on the previous build.
      ObjectSetInteger(0,PP+"MAXTRD",OBJPROP_READONLY,_dlock);
      ObjectSetString(0,PP+"MAXTRD",OBJPROP_TOOLTIP,_acc ? "Set in Session Terminal: Settings, Accounts. Every symbol on this account counts." : "Max trades a day on "+_Symbol+" (0 = no limit). Locks after the first "+_Symbol+" trade of the day.");
      ObjectSetInteger(0,PP+"MAXTRD",OBJPROP_COLOR,_dmax?COL_PANEL_WARN:COL_PANEL_NUMX);
   }
   ry+=ROWH;
   mkLabel(PP+"L_DLTZ",labelX,ry+6,DayResetLabel(),COL_PANEL_LBL,8);
   cy+=cardH+6;

   // ===== CHART SCALE =====
   cardH=PanelCardH(7);
   mkRect (PP+"C_SC",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_SC",labelX,cy+7,"CHART SCALE",COL_PANEL_SECT,8);
   ry=cy+23;
   mkLabel (PP+"L_SC",labelX,ry+6,"Padding",COL_PANEL_LBL,8);
   mkEdit  (PP+"SCPAD",box1,ry+2,BW,CH,Fmt(g_scalePadPips,0));
   cy+=cardH+6;

   // ===== TRADE COPIER =====
   // v8.80. Role cycles OFF -> LEAD -> FOLLOW. The rows below it are worked out once a second by the
   // copier (CopierSlowTick) and only drawn here: each follow account with its risk and state on a
   // Lead; where it copies from and the last copy on a Follow.
   cardH=PanelCardH(8);
   mkRect (PP+"C_CP",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_CP",labelX,cy+7,"TRADE COPIER",COL_PANEL_SECT,8);
   ry=cy+23;
   mkLabel (PP+"L_CPR",labelX,ry+6,"Role",COL_PANEL_LBL,8);
   mkButton(PP+"CPROLE",box1,ry+2,BW,CH,CopyRoleText(),COL_PANEL_BTN,CopyRoleColor());
   ObjectSetString(0,PP+"CPROLE",OBJPROP_TOOLTIP,"Trade copier: OFF, LEAD (you trade here) or FOLLOW (copies the Lead)");
   ry+=ROWH;
   {
      int nr=ArraySize(g_cpRowL);
      for(int i=0;i<nr;i++)
        {
         mkLabel (PP+"L_CP"+IntegerToString(i),labelX,ry+6,g_cpRowL[i],COL_PANEL_LBL,8);
         mkLabelR(PP+"V_CP"+IntegerToString(i),Rend,ry+6,g_cpRowV[i],g_cpRowC[i],8);
         ry+=ROWH;
        }
      for(int i=nr;i<CP_ROWS_MAX;i++){ ObjectDelete(0,PP+"L_CP"+IntegerToString(i)); ObjectDelete(0,PP+"V_CP"+IntegerToString(i)); }
   }
   cy+=cardH+6;

   // ===== SESSION TERMINAL SYNC =====
   cardH=PanelCardH(9);
   mkRect (PP+"C_SY",cardX,cy,cardW,cardH,COL_PANEL_CARD,COL_PANEL_CARD);
   mkLabel(PP+"ST_SY",labelX,cy+7,"SESSION TERMINAL SYNC",COL_PANEL_SECT,8);
   ry=cy+23;
   mkLabel (PP+"L_SYNC",labelX,ry+6,"Status",COL_PANEL_LBL,8);
   if(StringLen(g_syncTokenEff)>0)
     {
      // v9.08: "VPS" on the MT5 VPS; "aside: VPS" on a copy standing aside for it
      mkLabel (PP+"V_SYNC",labelX+58,ry+6,g_aside ? "aside: VPS" : ((g_onVps ? "VPS " : "ON ")+SyncTokenMasked()),g_aside ? COL_PANEL_WARN : COL_PANEL_ACC,8);
      ObjectSetString(0,PP+"V_SYNC",OBJPROP_TOOLTIP,g_aside ? "This account's EA is running on your MT5 VPS, so this copy does nothing - no trade management, no orders, nothing sent to Session Terminal. It takes over by itself if the VPS copy stops."
                                                            : (g_onVps ? "Running on your MT5 VPS: a copy of this EA on your PC stands aside while this one runs." : "Sync is on"));
      mkButton(PP+"SYNCCLR",box1,ry+2,BW,CH,"clear",COL_PANEL_BTN,COL_PANEL_BTX);
     }
   else
     {
      mkLabel (PP+"V_SYNC",labelX+58,ry+6,"no token",COL_PANEL_WARN,8);
      ObjectDelete(0,PP+"SYNCCLR");        // the only conditionally-created object: it must go
     }
   ry+=ROWH;                               // v9.02: App trading
   mkLabel (PP+"L_APPT",labelX,ry+6,"App trading",COL_PANEL_LBL,8);
   mkButton(PP+"APPTRD",box1,ry+2,BW,CH,AppTradeOn()?"ON":"OFF",COL_PANEL_BTN,AppTradeOn()?COL_PANEL_ACC:COL_PANEL_BTX);
   ObjectSetString(0,PP+"APPTRD",OBJPROP_TOOLTIP,"Place and manage trades from Session Terminal's Live Charts (OFF until you switch it on here)");
   cy+=cardH+6;

   g_clipOn=false;
   // Scroll bar: a 3px track along the right edge (over the cards since 8.85), only when there is more than the
   // window shows. The thumb's size is the share of the panel on view, its place how far down.
   if(g_scrollMax>0)
     {
      g_trackTop=bTop+6; g_trackH=showH-12;
      g_thumbH=(int)MathRound((double)g_trackH*g_viewH/(double)g_contentH);
      if(g_thumbH<16) g_thumbH=16;
      if(g_thumbH>g_trackH) g_thumbH=g_trackH;
      g_thumbTop=g_trackTop+(int)MathRound((double)(g_trackH-g_thumbH)*g_stops[g_panelScroll]/(double)g_stops[g_scrollMax]);
      // v8.85: the cards now run under the bar (full width), and MT5 draws objects in the order they were made - a
      // card re-made on a scroll covered the bar (Nestor: "the scrolling bar that has gone below the panels"). So
      // the bar is re-made last, every time, and always sits on top.
      ObjectDelete(0,PP+"SB_TRK"); ObjectDelete(0,PP+"SB_THM");
      // Flush with the panel's right edge (8.85, Nestor: "move the scrollbar totally to the right of the panel"),
      // 4 px wide ("the tiniest bit thicker" - was 3).
      mkRect(PP+"SB_TRK",x+w-4,g_trackTop,4,g_trackH,COL_PANEL_LINE,COL_PANEL_LINE);
      mkRect(PP+"SB_THM",x+w-4,g_thumbTop,4,g_thumbH,COL_PANEL_ICON,COL_PANEL_ICON);
     }
   else { ObjectDelete(0,PP+"SB_TRK"); ObjectDelete(0,PP+"SB_THM"); g_trackH=0; }

   g_panelH=titleH+showH;
   DrawHint();
   ChartRedraw();
  }


//==================================================================
//  PANEL EVENT HANDLING
//==================================================================
double ReadEdit(string name){ return StringToDouble(ObjectGetString(0,name,OBJPROP_TEXT)); }

void HandleClick(string s)
  {
   if(s==PP+"TOGGLE"){ g_panelOpen=!g_panelOpen; BuildPanel(); return; }
   if(s==PP+"QUIT")
     {
      SaveState();                 // keep settings for next time
      DeleteByPrefix(PFX);         // remove every panel + chart object
      Comment("");
      ChartRedraw();
      ExpertRemove();              // detach the EA from the chart
      return;
     }
   if(s==PP+"MASTER")
     {
      // The daily-limit guard belongs on the way ON only, exactly as before: the limit must
      // never be circumvented by flicking the switch, but it must never trap you either.
      if(!g_active && DayLimitReached()){ Flash(_Symbol+" daily limit reached ("+IntegerToString(g_maxTradesDay)+((g_maxTradesDay==1) ? " trade" : " trades")+"). Stays off until your next day."); Warn(_Symbol+" daily trade limit reached - stays off until next day."); return; }
      MasterSet(!g_active);
      return;
     }
   if(s==PP+"SYNCCLR"){ SyncTokenClear(); BuildPanel(); return; }
   if(s==PP+"SCREFRAME"){ ChartSetInteger(0,CHART_SCALEFIX,false); if(!g_scaleLock){ g_scaleLock=true; SaveState(); } ApplyScaleLock(); BuildPanel(); return; }
   if(s==PP+"ORDKIND"){ SwitchOrderKind(); return; }
   if(s==PP+"EXECKEY"){ g_awaitKey=!g_awaitKey; BuildPanel(); return; }
   if(s==PP+"RISKMODE"){ CycleRiskMode(); return; }
   if(s==PP+"EXEC"){ ToggleExecMode(); return; }
   if(s==PP+"TRADE"){ if(g_execMode) PlaceTrade(); else Flash("Turn EXEC MODE on first."); return; }
   if(s==PP+"RISKOFF"){ RiskOffHalf(); return; }
   if(s==PP+"CXL"){ CancelPending(); return; }
   if(s==PP+"CLOSE"){ CloseAll(); return; }
   if(s==PP+"TPMODE"){ g_tpMode=(g_tpMode==TP_BY_RR)?TP_BY_PIPS:TP_BY_RR; if(g_execMode) RedrawTargets(); BuildPanel(); return; }
   // A BUTTON, so it belongs here and not in HandleEndEdit - that one fires on
   // CHARTEVENT_OBJECT_ENDEDIT, which a button never raises.
   if(s==PP+"BEOMODE"){ g_beOffMode=(g_beOffMode==BEOFF_BY_RR)?BEOFF_BY_PIPS:BEOFF_BY_RR; SaveState(); BuildPanel(); return; }
   if(s==PP+"TSUNIT"){ g_tsUnit=(g_tsUnit==BEOFF_BY_RR)?BEOFF_BY_PIPS:BEOFF_BY_RR; SaveState(); BuildPanel(); return; }
   if(s==PP+"TSADD")
     {
      if(g_tsCount<TS_MAX) g_tsCount++;    // its line appears next tick via EnsureTrailLines
      SaveState(); BuildPanel(); return;
     }
   if(s==PP+"TSDEL")
     {
      if(g_tsCount>0)
        {
         int gone=--g_tsCount;
         // Drop the line now rather than waiting a tick, and clear its fired flag so re-adding
         // the step gives a live trigger instead of a greyed one left over from this trade.
         ObjectDelete(0,TsName(gone)); ObjectDelete(0,TsTxt(gone));
         g_tsFired[gone]=false; g_tsTrig[gone]=0.0;
         SaveTrailState();
        }
      SaveState(); BuildPanel(); return;
     }
   if(s==PP+"PCADD")
     {
      if(g_pcCount<PC_MAX) g_pcCount++;    // its line appears next tick via EnsurePcLines
      SaveState(); BuildPanel(); return;
     }
   if(s==PP+"PCDEL")
     {
      if(g_pcCount>0)
        {
         int gone=--g_pcCount;
         ObjectDelete(0,PcName(gone)); ObjectDelete(0,PcTxt(gone));
         g_pcFired[gone]=false; g_pcTrig[gone]=0.0; g_pcFails[gone]=0;
         SavePcState();
        }
      SaveState(); BuildPanel(); return;
     }
   if(s==PP+"CPROLE"){ CopySetRole((ENUM_COPY_ROLE)(((int)g_copyRole+1)%3)); return; }   // v8.80 copier role
   if(s==PP+"APPTRD")                     // v9.02 App trading on / off - the app hears it at once
     {
      bool on=!AppTradeOn(); GlobalVariableSet(StateKey("appTrade"),on?1.0:0.0); BuildPanel(); ChartRedraw();
      g_hiAgain=true;                      // the live line tells the app (LwService)
      Print("App trading ",(on?"ON: Session Terminal can place and manage trades on this chart.":"OFF: Session Terminal cannot trade on this chart."));
      return;
     }
   for(int i=0;i<6;i++)
      if(s==PP+"TPON"+IntegerToString(i)){ g_tpOn[i]=!g_tpOn[i]; if(g_execMode) RedrawTargets(); BuildPanel(); return; }
  }

void HandleEndEdit(string s)
  {
   if(s==PP+"RISKVAL"){ RiskValSet(ReadEdit(s)); SaveState(); return; }
   if(s==PP+"MINSL"){ g_minSL=ReadEdit(s); SaveState(); return; }
   if(s==PP+"MAXSL"){ g_maxSL=ReadEdit(s); SaveState(); return; }
   if(s==PP+"BERR"){ g_beRR=ReadEdit(s); SaveState(); return; }
   if(s==PP+"BEOFF"){ g_beOffset=ReadEdit(s); SaveState(); return; }
   for(int i=0;i<TS_MAX;i++)
      if(s==PP+"TSDEST"+IntegerToString(i)){ g_tsDest[i]=ReadEdit(s); SaveState(); return; }
   for(int i=0;i<PC_MAX;i++)               // v8.87: a share of the original size, 1-100
      if(s==PP+"PCPCT"+IntegerToString(i))
        {
         double v=ReadEdit(s); if(v<1) v=1; if(v>100) v=100;
         g_pcPct[i]=v; SaveState(); BuildPanel();
         if(ObjectFind(0,PcName(i))>=0) SetLineText(PcTxt(i),LinePrice(PcName(i)),PcLineLbl(i),g_pcFired[i]?COL_LINE_TSD:COL_LINE_PC);
         return;
        }
   if(s==PP+"SCPAD"){ g_scalePadPips=ReadEdit(s); if(g_scaleLock){ ChartSetInteger(0,CHART_SCALEFIX,false); ApplyScaleLock(); } SaveState(); return; }
   if(s==PP+"MAXTRD"){ if(g_ruDayTrades>0){ Warn("Max trades is set in Session Terminal: Settings, Accounts."); BuildPanel(); return; } RefreshDayCount(); if(g_tradesToday>=1){ Warn("Max trades is locked after your first "+_Symbol+" trade today - unlocks next day."); BuildPanel(); return; } g_maxTradesDay=(int)ReadEdit(s); if(g_maxTradesDay<0) g_maxTradesDay=0; RefreshDayCount(); SaveState(); BuildPanel(); return; }
   for(int i=0;i<6;i++)
     {
      if(s==PP+"TPVAL"+IntegerToString(i)){ g_tpVal[i]=ReadEdit(s); SaveState(); return; }
      if(s==PP+"TPPCT"+IntegerToString(i)){ g_tpPct[i]=ReadEdit(s); SaveState(); return; }
     }
  }

//==================================================================
//  MOUSE HELPERS
//==================================================================
bool OverPanel(int x,int y){ return (x>=_s(PX) && x<=_s(PX)+_s(PWID) && y>=_s(PY) && y<=_s(PY)+_s(g_panelH)); }

// Is the cursor near a draggable line (entry / TP / BE)? Then a press = drag, not execute.
bool OverDraggableLine(int x,int y)
  {
   string names[20]; int n=0;      // ENTRY + BE + 6 TP + TS_MAX triggers + PC_MAX partial lines
   if(ObjectFind(0,LN_ENTRY)>=0) names[n++]=LN_ENTRY;
   if(ObjectFind(0,LN_BE)>=0)    names[n++]=LN_BE;
   for(int i=0;i<TS_MAX;i++) if(ObjectFind(0,TsName(i))>=0) names[n++]=TsName(i);
   for(int i=0;i<PC_MAX;i++) if(ObjectFind(0,PcName(i))>=0) names[n++]=PcName(i);
   for(int i=0;i<6;i++){ string t=LN_TP+IntegerToString(i); if(ObjectFind(0,t)>=0) names[n++]=t; }
   for(int i=0;i<n;i++)
     {
      int ly=PriceToY(LinePrice(names[i]));
      if(ly>=0 && MathAbs(y-ly)<=6) return true;
     }
   return false;
  }

//==================================================================
//  STATE PERSISTENCE  (survives restarts / reboots)
//==================================================================
// All settings are stored in MT5 global variables, keyed per symbol+magic
// so multiple charts keep separate settings. GVs persist across restarts.
string StateKey(string field){ return "MM_"+(string)InpMagic+"_"+_Symbol+"_"+field; }
// v9.02 (Nestor, 18 Oct 2026: "this is going to have to go in the main panel for users to be aware of it more"): App trading - placing
// and managing trades from Session Terminal - is a button on the panel (SESSION TERMINAL SYNC), kept per chart; the input only
// gives its first value. It is switched on here only: nothing in the app can switch it on.
bool AppTradeOn(){ string k=StateKey("appTrade"); return GlobalVariableCheck(k) ? (GlobalVariableGet(k)>0.5) : InpAppTrade; }

void SaveState()
  {
   GlobalVariableSet(StateKey("orderKind"), (double)g_orderKind);
   GlobalVariableSet(StateKey("riskMode"),  (double)g_riskMode);
   GlobalVariableSet(StateKey("riskPct"),   g_riskPercent);
   GlobalVariableSet(StateKey("riskAmt"),   g_riskAmount);
   GlobalVariableSet(StateKey("fixedLot"),  g_fixedLot);
   GlobalVariableSet(StateKey("minSL"),     g_minSL);
   GlobalVariableSet(StateKey("maxSL"),     g_maxSL);
   GlobalVariableSet(StateKey("tpMode"),    (double)g_tpMode);
   GlobalVariableSet(StateKey("beOffMode"), (double)g_beOffMode);
   GlobalVariableSet(StateKey("tpOn"),      g_tpOn[0]?1:0);
   GlobalVariableSet(StateKey("tpVal"),     g_tpVal[0]);
   GlobalVariableSet(StateKey("tpPct"),     g_tpPct[0]);
   GlobalVariableSet(StateKey("useBE"),     g_useBE?1:0);
   GlobalVariableSet(StateKey("beOffset"),  g_beOffset);
   GlobalVariableSet(StateKey("tsUnit"),    (double)g_tsUnit);
   GlobalVariableSet(StateKey("tsCount"),   (double)g_tsCount);
   for(int i=0;i<TS_MAX;i++)
      GlobalVariableSet(StateKey("tsDest"+IntegerToString(i)), g_tsDest[i]);
   GlobalVariableSet(StateKey("pcCount"),   (double)g_pcCount);
   for(int i=0;i<PC_MAX;i++)
      GlobalVariableSet(StateKey("pcPct"+IntegerToString(i)), g_pcPct[i]);
   GlobalVariableSet(StateKey("beRR"),      g_beRR);
   GlobalVariableSet(StateKey("scaleLock"), g_scaleLock?1:0);
   GlobalVariableSet(StateKey("scalePad"),  g_scalePadPips);
   GlobalVariableSet(StateKey("panelOpen"), g_panelOpen?1:0);
   GlobalVariableSet(StateKey("active"),    g_active?1:0);
   GlobalVariableSet(StateKey("pausedLimit"), g_pausedByLimit?1:0);
   GlobalVariableSet(StateKey("execKey"),   (double)g_execKey);
   GlobalVariableSet(StateKey("panelX"),    (double)PX);
   GlobalVariableSet(StateKey("panelY"),    (double)PY);
   GlobalVariableSet(StateKey("maxTrd"),     (double)g_maxTradesDay);
   GlobalVariableSet(StateKey("saved"),     1);   // marker that a saved state exists

   // Commit to disk NOW rather than trusting a clean terminal shutdown. MT5 only
   // writes global variables when it closes properly, so a crash, a force-quit or a
   // power cut would otherwise discard everything changed this session. Saves are
   // user-driven (a handful per session), so the write cost is irrelevant.
   GlobalVariablesFlush();
  }

// Returns true if a previously saved state was found and loaded.
bool LoadState()
  {
   if(!GlobalVariableCheck(StateKey("saved"))) return false;   // nothing saved yet
   g_orderKind  =(ENUM_ORDER_KIND)(int)GlobalVariableGet(StateKey("orderKind"));
   g_riskMode   =(ENUM_RISK_MODE)(int)GlobalVariableGet(StateKey("riskMode"));
   g_riskPercent=GlobalVariableGet(StateKey("riskPct"));
   g_riskAmount =GlobalVariableGet(StateKey("riskAmt"));
   g_fixedLot   =GlobalVariableGet(StateKey("fixedLot"));
   g_minSL      =GlobalVariableGet(StateKey("minSL"));
   g_maxSL      =GlobalVariableGet(StateKey("maxSL"));
   g_tpMode     =(ENUM_TP_MODE)(int)GlobalVariableGet(StateKey("tpMode"));
   g_beOffMode  =(ENUM_BEOFF_MODE)(int)GlobalVariableGet(StateKey("beOffMode"));
   g_tpOn[0]    =(GlobalVariableGet(StateKey("tpOn"))>0.5);
   g_tpVal[0]   =GlobalVariableGet(StateKey("tpVal"));
   g_tpPct[0]   =GlobalVariableGet(StateKey("tpPct"));
   g_useBE      =(GlobalVariableGet(StateKey("useBE"))>0.5);
   g_beOffset   =GlobalVariableGet(StateKey("beOffset"));
   g_beRR       =GlobalVariableGet(StateKey("beRR"));
   // Guarded individually: a state saved by an older build has none of these keys, and a
   // missing GlobalVariable reads back as 0 - which would silently switch every step off.
   if(GlobalVariableCheck(StateKey("tsUnit"))) g_tsUnit=(ENUM_BEOFF_MODE)(int)GlobalVariableGet(StateKey("tsUnit"));
   // Guarded so an absent key leaves the declared default (empty) rather than reading back as
   // a zero that happens to mean the same thing - and so a saved count survives a restart,
   // including a saved zero from deleting the last step.
   if(GlobalVariableCheck(StateKey("tsCount"))) g_tsCount=(int)GlobalVariableGet(StateKey("tsCount"));
   if(g_tsCount<0)      g_tsCount=0;
   if(g_tsCount>TS_MAX) g_tsCount=TS_MAX;
   for(int i=0;i<TS_MAX;i++)
     {
      string kDs=StateKey("tsDest"+IntegerToString(i));
      if(GlobalVariableCheck(kDs)) g_tsDest[i]=GlobalVariableGet(kDs);
     }
   // v8.87 partial closes - guarded the same way, so an older saved state keeps the empty default.
   if(GlobalVariableCheck(StateKey("pcCount"))) g_pcCount=(int)GlobalVariableGet(StateKey("pcCount"));
   if(g_pcCount<0)      g_pcCount=0;
   if(g_pcCount>PC_MAX) g_pcCount=PC_MAX;
   for(int i=0;i<PC_MAX;i++)
     {
      string kPc=StateKey("pcPct"+IntegerToString(i));
      if(GlobalVariableCheck(kPc)){ g_pcPct[i]=GlobalVariableGet(kPc); if(g_pcPct[i]<1) g_pcPct[i]=1; if(g_pcPct[i]>100) g_pcPct[i]=100; }
     }
   if(GlobalVariableCheck(StateKey("scaleLock"))) g_scaleLock=(GlobalVariableGet(StateKey("scaleLock"))>0.5);
   if(GlobalVariableCheck(StateKey("scalePad")))  g_scalePadPips=GlobalVariableGet(StateKey("scalePad"));
   g_panelOpen  =(GlobalVariableGet(StateKey("panelOpen"))>0.5);
   g_active     =(GlobalVariableGet(StateKey("active"))>0.5);
   if(GlobalVariableCheck(StateKey("pausedLimit"))) g_pausedByLimit=(GlobalVariableGet(StateKey("pausedLimit"))>0.5);
   g_execKey    =(int)GlobalVariableGet(StateKey("execKey"));
   PX           =(int)GlobalVariableGet(StateKey("panelX"));
   PY           =(int)GlobalVariableGet(StateKey("panelY"));
   // 8.85 (Nestor, 30 Sep: "bring the whole panel down by the smallest amount"): 4 px lower, clear of the chart's
   // symbol line. A panel still at the old default comes down with it; one moved on purpose stays where it is.
   if(PY==22) PY=26;
   if(GlobalVariableCheck(StateKey("maxTrd"))) g_maxTradesDay=(int)GlobalVariableGet(StateKey("maxTrd"));
   g_panelScroll=0;   // v8.80: the panel always opens scrolled to the top (Nestor), never where it was left
   // rebuild the exec-key display character from the stored key code
   g_execKeyChar=CharToString((uchar)g_execKey); StringToUpper(g_execKeyChar);
   // safety: keep values sane after load
   if(g_minSL<=0) g_minSL=InpMinSLpips;
   if(g_maxSL<=0) g_maxSL=InpMaxSLpips;
   if(g_minSL>g_maxSL){ double t=g_minSL; g_minSL=g_maxSL; g_maxSL=t; }
   return true;
  }

//==================================================================
//  SESSION TERMINAL SYNC  (push closed trades to the journal app)
//==================================================================
// Persist the sync token to the terminal's Files folder so re-opening the EA from the
// Navigator (which reloads default inputs) doesn't lose it. Stored locally on this PC only.
string SyncTokenLoad()
  {
   if(!FileIsExist(SYNC_TOKEN_FILE)){ Print("Session Terminal: no saved sync token file yet."); return ""; }
   int h=FileOpen(SYNC_TOKEN_FILE, FILE_READ|FILE_TXT|FILE_ANSI);
   if(h==INVALID_HANDLE){ PrintFormat("Session Terminal: could not read saved sync token (file error %d).",GetLastError()); return ""; }
   string s = FileIsEnding(h) ? "" : FileReadString(h);
   FileClose(h);
   StringTrimLeft(s); StringTrimRight(s);
   return s;
  }
void SyncTokenSave(string tok)
  {
   int h=FileOpen(SYNC_TOKEN_FILE, FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(h==INVALID_HANDLE){ PrintFormat("Session Terminal: FAILED to save sync token (file error %d).",GetLastError()); return; }
   FileWriteString(h, tok);
   FileFlush(h);
   FileClose(h);
   PrintFormat("Session Terminal: sync token saved to file (len=%d) - it will be remembered next time.",StringLen(tok));
  }
// Masked token for the panel (shows only the last 4 chars).
string SyncTokenMasked()
  {
   int n=StringLen(g_syncTokenEff);
   if(n==0) return "--";
   return "..."+StringSubstr(g_syncTokenEff, (n>4?n-4:0));
  }
// Wipe the saved token (turns sync off until a token is entered again).
void SyncTokenClear()
  {
   g_syncTokenEff="";
   g_syncCatchupPending=false;
   if(FileIsExist(SYNC_TOKEN_FILE)) FileDelete(SYNC_TOKEN_FILE);
   Print("Session Terminal: sync token cleared - sync is now off until you enter a token again.");
  }
// ---- durable "already synced" record --------------------------------------
// MT5 auto-deletes GlobalVariables not touched for ~4 weeks (and some recompiles
// wipe them), which used to make the EA re-push old trades. We now persist the sent
// position ids to a file in the Common data folder, so the record survives restarts,
// recompiles and the 4-week purge. The startup catch-up reads it to sync anything that
// closed while MT5/the PC was off.
ulong  g_syncedIds[];
bool   g_syncedLoaded=false;

string SyncMarkKey(ulong posId){ return "MMS_"+(string)posId; }
string SyncSentFile(){ return "SessionTool_synced_"+(string)AccountInfoInteger(ACCOUNT_LOGIN)+".txt"; }

void SyncLoadSent()
  {
   if(g_syncedLoaded) return;
   g_syncedLoaded=true;
   ArrayResize(g_syncedIds,0);
   int h=FileOpen(SyncSentFile(),FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return;
   while(!FileIsEnding(h))
     {
      string line=FileReadString(h);
      ulong  id=(ulong)StringToInteger(line);
      if(id>0){ int n=ArraySize(g_syncedIds); ArrayResize(g_syncedIds,n+1); g_syncedIds[n]=id; }
     }
   FileClose(h);
  }

bool SyncInMemory(ulong posId)
  {
   for(int i=0;i<ArraySize(g_syncedIds);i++) if(g_syncedIds[i]==posId) return true;
   return false;
  }

void SyncMarkPushed(ulong posId)
  {
   if(posId==0) return;
   SyncLoadSent();
   if(SyncInMemory(posId)) return;
   int n=ArraySize(g_syncedIds); ArrayResize(g_syncedIds,n+1); g_syncedIds[n]=posId;
   int h=FileOpen(SyncSentFile(),FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h!=INVALID_HANDLE){ FileSeek(h,0,SEEK_END); FileWrite(h,(string)posId); FileClose(h); }
   GlobalVariableSet(SyncMarkKey(posId),1.0);   // harmless legacy marker, kept for back-compat
  }

bool SyncAlreadyPushed(ulong posId)
  {
   SyncLoadSent();
   if(SyncInMemory(posId)) return true;
   // one-time migration: a still-present legacy GlobalVariable marker means it was already sent
   if(GlobalVariableCheck(SyncMarkKey(posId))){ SyncMarkPushed(posId); return true; }
   return false;
  }

//------------------------------------------------------------------
//  WITHDRAWALS (v8.5)
//  A prop firm pays out by taking the money out of the MT5 account, which MT5 records as a
//  BALANCE deal with a negative amount. The app offers each one as a payout, so the account's
//  balance there drops exactly when MT5's does. Sent once per deal: the MMB_<deal> global is
//  set only on a 200, so a failed post is simply retried on the next scan.
//------------------------------------------------------------------
void BalEnqueue(ulong deal)
  {
   if(deal==0 || GlobalVariableCheck("MMB_"+(string)deal)) return;
   for(int i=0;i<ArraySize(g_balQueue);i++) if(g_balQueue[i]==deal) return;
   int n=ArraySize(g_balQueue); ArrayResize(g_balQueue,n+1); g_balQueue[n]=deal;
  }

string JsonEsc(string v)
  {
   StringReplace(v,"\\","\\\\");
   StringReplace(v,"\"","\\\"");
   StringReplace(v,"\r"," "); StringReplace(v,"\n"," ");
   return v;
  }

void BalFlush(int maxN)
  {
   if(StringLen(g_syncTokenEff)==0) return;
   int done=0;
   while(ArraySize(g_balQueue)>0 && done<maxN)
     {
      ulong deal=g_balQueue[0];
      for(int i=1;i<ArraySize(g_balQueue);i++) g_balQueue[i-1]=g_balQueue[i];
      ArrayResize(g_balQueue,ArraySize(g_balQueue)-1);
      done++;
      if(!HistoryDealSelect(deal)) continue;          // gone from history: nothing to send
      double amt=HistoryDealGetDouble(deal,DEAL_PROFIT);
      if(amt>=0) continue;
      string json=StringFormat(
         "{\"token\":\"%s\",\"kind\":\"balance\",\"deal\":%I64u,\"login\":%I64d,\"amount\":%s,\"time\":\"%s\",\"comment\":\"%s\"}",
         g_syncTokenEff,deal,AccountInfoInteger(ACCOUNT_LOGIN),DoubleToString(amt,2),
         SyncIso((datetime)HistoryDealGetInteger(deal,DEAL_TIME)),
         JsonEsc(HistoryDealGetString(deal,DEAL_COMMENT)));
      if(SyncPost(json)) GlobalVariableSet("MMB_"+(string)deal,1.0);
     }
  }

string SyncIso(datetime t)
  {
   // t is broker SERVER time. Convert to UTC so the Session Terminal app can localise it
   // to the user's own timezone. v8.7: the offset in force AT t, not right now - a trade
   // re-synced after a clock change was otherwise moved by an hour.
   long off=SrvOffAt(t);
   datetime g=(datetime)((long)t-off);
   string s=TimeToString(g,TIME_DATE|TIME_SECONDS);   // "YYYY.MM.DD HH:MM:SS" (UTC)
   StringReplace(s,".","-");
   StringReplace(s," ","T");
   return s+"Z";
  }

bool SyncPost(string json)
  {
   char post[]; StringToCharArray(json,post,0,StringLen(json),CP_UTF8);
   char result[]; string rh;
   string headers="Content-Type: application/json\r\nAuthorization: Bearer "+SYNC_KEY+"\r\n";
   ResetLastError();
   int code=WebRequest("POST",InpSyncURL,headers,5000,post,result,rh);
   if(code==-1)
     {
      int err=GetLastError();
      if(err==4060)
         PrintFormat("Session Terminal sync: '%s' not allowed. Add it under Tools > Options > Expert Advisors > Allow WebRequest.",InpSyncURL);
      else
         PrintFormat("Session Terminal sync: WebRequest failed (error %d).",err);
      return false;
     }
   if(code==200) return true;
   PrintFormat("Session Terminal sync: server returned HTTP %d (%s)",code,CharArrayToString(result));
   return false;
  }

bool SyncCollectAndPush(ulong posId)
  {
   if(SyncAlreadyPushed(posId)) return true;
   if(!HistorySelectByPosition(posId)) return false;
   int n=HistoryDealsTotal();
   double inVol=0,inPV=0,outVol=0,outPV=0,pnl=0,feeRaw=0;
   double exPrice[], exVol[]; long exTime[]; int outCnt=0;
   datetime openT=0,closeT=0;
   string sym=""; int dirIn=0; bool haveIn=false;
   // The stop MT5 itself recorded on the deals (v8.4). An ENTRY deal carries the stop of the order
   // that opened it; an EXIT deal carries the position's stop at the moment it closed. Neither
   // needs the EA to have been running, which is what makes them the evidence for a trade placed
   // outside it - and for a stop widened while the terminal was shut, if that stop closed it.
   double inSL=0; double exSL[]; int exSLn=0;
   for(int i=0;i<n;i++)
     {
      ulong dt=HistoryDealGetTicket(i);
      if(dt==0) continue;
      long   de   =HistoryDealGetInteger(dt,DEAL_ENTRY);
      long   dtype=HistoryDealGetInteger(dt,DEAL_TYPE);
      double price=HistoryDealGetDouble (dt,DEAL_PRICE);
      double vol  =HistoryDealGetDouble (dt,DEAL_VOLUME);
      double prof =HistoryDealGetDouble (dt,DEAL_PROFIT);
      double swp  =HistoryDealGetDouble (dt,DEAL_SWAP);
      double com  =HistoryDealGetDouble (dt,DEAL_COMMISSION);
      datetime tt =(datetime)HistoryDealGetInteger(dt,DEAL_TIME);
      if(sym=="") sym=HistoryDealGetString(dt,DEAL_SYMBOL);
      pnl+=prof+swp+com;
      feeRaw+=swp+com;
      if(de==DEAL_ENTRY_IN)
        {
         inVol+=vol; inPV+=price*vol;
         if(!haveIn){ openT=tt; dirIn=(dtype==DEAL_TYPE_BUY)?1:-1; haveIn=true; inSL=HistoryDealGetDouble(dt,DEAL_SL); }
         else if(tt<openT) openT=tt;
        }
      else if(de==DEAL_ENTRY_OUT || de==DEAL_ENTRY_INOUT || de==DEAL_ENTRY_OUT_BY)
        {
         outVol+=vol; outPV+=price*vol;
         if(tt>closeT) closeT=tt;
         double dsl=HistoryDealGetDouble(dt,DEAL_SL);
         if(dsl>0){ ArrayResize(exSL,exSLn+1); exSL[exSLn]=dsl; exSLn++; }
         // Keep each exit, not just the running totals. exitPrice below is a volume-weighted
         // average, which for a scale-out is a price the chart never printed - fine as a summary,
         // useless as a record of what was actually done.
         ArrayResize(exPrice,outCnt+1); ArrayResize(exVol,outCnt+1); ArrayResize(exTime,outCnt+1);
         // UTC, like open_time, close_time and every logged stop move. This shipped raw SERVER
         // time while its neighbours were converted, so on a UTC+3 broker the exit was stamped
         // three hours after the close_time in the same row (14:57:12 against 11:57:16Z on
         // ticket 166207851). MoveLog carries the same note about the same mistake.
         exPrice[outCnt]=price; exVol[outCnt]=vol; exTime[outCnt]=(long)tt-SrvOffAt(tt);
         outCnt++;
        }
     }
   if(!haveIn || inVol<=0) return false;
   double entryPrice=inPV/inVol;
   double exitPrice =(outVol>0)?outPV/outVol:0.0;
   string dir=(dirIn>0)?"buy":"sell";
   int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS); if(dg<=0) dg=g_digits;

   // The broker ACCOUNT this trade belongs to. Without it the app receives an undifferentiated
   // stream: two prop accounts syncing under one token produce trades that are indistinguishable
   // except by symbol, time and lot size, so filing an import is guesswork - and a wrong guess
   // silently moves the wrong account's balance, floor and challenge progress, permanently.
   long login=AccountInfoInteger(ACCOUNT_LOGIN);

   string json=StringFormat(
      "{\"token\":\"%s\",\"ticket\":%I64u,\"login\":%I64d,\"symbol\":\"%s\",\"direction\":\"%s\",\"lots\":%s,\"entry_price\":%s,\"exit_price\":%s,\"open_time\":\"%s\",\"close_time\":\"%s\",\"pnl\":%s,\"costs\":%s",
      g_syncTokenEff,posId,login,sym,dir,
      DoubleToString(inVol,2),
      DoubleToString(entryPrice,dg),
      DoubleToString(exitPrice,dg),
      SyncIso(openT),SyncIso(closeT),
      DoubleToString(pnl,2),
      DoubleToString(-feeRaw,2));

   // Append the EA-only detail if this trade was stamped at entry.
   string sk="MMD_"+(string)posId+"_";
   bool haveDetail=GlobalVariableCheck(sk+"sl");
   // The unit every *_pips number of this trade is in (v8.0). Stamped at entry; a trade stamped by
   // a pre-8.0 build was measured in pips; an unstamped trade (placed outside the EA) gets the unit
   // its symbol resolves to now, so the app can still label anything it derives from the prices.
   int du=haveDetail ? (GlobalVariableCheck(sk+"du") ? (int)GlobalVariableGet(sk+"du") : DU_PIPS) : DistUnitFor(sym);
   json+=StringFormat(",\"dist_unit\":\"%s\"", du==DU_POINTS?"points":(du==DU_TICKS?"ticks":"pips"));
   // And the price size of one of those units, so the app can turn a price move into the same
   // unit exactly - it cannot know a symbol's digits or tick size on its own.
   json+=StringFormat(",\"unit_size\":%s", DoubleToString(UnitSizeOf(sym,du),8));
   double unitSz=UnitSizeOf(sym,du);
   // A trade placed OUTSIDE the EA has no stamp, so until v8.4 it reached the journal and the
   // leaderboard with no stop and no risk at all - a 34-lot trade read exactly like a 1-lot one.
   // Its real stop is known: the one on the order that opened it (DEAL_SL of the entry deal), or,
   // for a stop added after the fill, the first one this EA saw on the live position.
   double iniSL=(inSL>0) ? inSL : (GlobalVariableCheck(sk+"isl") ? GlobalVariableGet(sk+"isl") : 0.0);
   if(!haveDetail && unitSz>0 && RiskAtStop(sym,dirIn,inVol,entryPrice,iniSL)>0)
      json+=StringFormat(",\"sl_pips\":%s,\"risk_gbp\":%s",
                         DoubleToString(MathAbs(entryPrice-iniSL)/unitSz,2),
                         DoubleToString(RiskAtStop(sym,dirIn,inVol,entryPrice,iniSL),2));
   // The WIDEST stop the trade ever had, from every source there is: the initial stop, each move
   // logged live, and the stop in force at each exit. A stop dragged further away after entry
   // raises the risk the trade actually carried, and the entry stamp can never show that - it is
   // written once, at the fill. Omitted when no stop was ever known, so NULL means "unknown".
   double wideD=0;
   if(haveDetail && unitSz>0) wideD=GlobalVariableGet(sk+"sl")*unitSz;
   wideD=MathMax(wideD,AdverseDist(dirIn,entryPrice,iniSL));
   for(int k=0;k<exSLn;k++) wideD=MathMax(wideD,AdverseDist(dirIn,entryPrice,exSL[k]));
   int mvN=GlobalVariableCheck(sk+"shn") ? (int)GlobalVariableGet(sk+"shn") : 0;
   for(int k=0;k<mvN && k<64;k++)
      if(GlobalVariableCheck(sk+"sh"+(string)k+"p"))
         wideD=MathMax(wideD,AdverseDist(dirIn,entryPrice,GlobalVariableGet(sk+"sh"+(string)k+"p")));
   if(wideD>0 && unitSz>0)
     {
      double wideRisk=RiskAtStop(sym,dirIn,inVol,entryPrice,entryPrice-dirIn*wideD);
      if(wideRisk>0)
         json+=StringFormat(",\"sl_max_pips\":%s,\"risk_max_gbp\":%s",
                            DoubleToString(wideD/unitSz,2),DoubleToString(wideRisk,2));
     }
   if(haveDetail)
     {
      double slp=GlobalVariableGet(sk+"sl");
      double rsk=GlobalVariableCheck(sk+"risk")?GlobalVariableGet(sk+"risk"):0.0;
      double tpr=GlobalVariableCheck(sk+"tpr") ?GlobalVariableGet(sk+"tpr") :0.0;
      double tpp=GlobalVariableCheck(sk+"tpp") ?GlobalVariableGet(sk+"tpp") :0.0;
      double mfp=GlobalVariableCheck(sk+"mfe") ?GlobalVariableGet(sk+"mfe") :0.0;
      double mfr=(slp>0)? mfp/slp : 0.0;
      json+=StringFormat(",\"sl_pips\":%s,\"risk_gbp\":%s,\"tp_r\":%s,\"tp_pips\":%s,\"mfe_pips\":%s,\"mfe_r\":%s",
                         DoubleToString(slp,2),DoubleToString(rsk,2),
                         DoubleToString(tpr,2),DoubleToString(tpp,1),
                         DoubleToString(mfp,1),DoubleToString(mfr,2));
     }
   // Where the stop and target were MOVED to, and when: [[epoch,price],...]. Recorded live in
   // SyncTrackMFE because MT5 discards modifications at close. Omitted entirely when nothing
   // moved, so the columns stay NULL rather than reading as "an empty history was observed" -
   // which matters, because a trade taken while the terminal was shut also has none.
   // Every exit in fill order: [[epoch, price, volume], ...]. A position closed in one go still
   // ships a one-entry ledger on purpose - NULL in the database then means "a build that never
   // reported this", which must not look like "closed in one go". Unbounded: the spread series
   // already carries up to 720 samples, so a handful of partials costs nothing.
   if(outCnt>0)
     {
      string ex="[";
      for(int k=0;k<outCnt;k++)
        {
         if(k>0) ex+=",";
         ex+=StringFormat("[%I64d,%s,%s]",exTime[k],
                          DoubleToString(exPrice[k],dg),DoubleToString(exVol[k],2));
        }
      ex+="]";
      json+=",\"exits\":"+ex;
     }
   string slMoves=MoveJson(sk,"sh",dg), tpMoves=MoveJson(sk,"th",dg);
   if(StringLen(slMoves)>0) json+=",\"sl_moves\":"+slMoves;
   if(StringLen(tpMoves)>0) json+=",\"tp_moves\":"+tpMoves;
   // The broker's spread, minute by minute over the life of the trade. Shipped AT CLOSE (v5.4):
   // every M1 bar it needs already exists the moment the position closes, yet it used to travel
   // only with the post-mortem, which deliberately waits for 23:59:59 server time on any trade
   // that did not hit TP or SL - so the replay's spread readout stayed blank for up to fifteen
   // hours for no reason. The post-mortem still sends it too; merge-on-write means the second
   // copy simply overwrites the first with identical data.
   string spreadNow=PM_SpreadSeries(sym,openT,closeT);
   if(StringLen(spreadNow)>0) json+=",\"spread\":"+spreadNow;
   json+="}";

   if(SyncPost(json))
     {
      SyncMarkPushed(posId);
      CE_Queue(posId,sym,openT,closeT);   // Trade Replay: queue this trade's candle export

      // Hand this trade to the post-mortem BEFORE the stamp is cleared - the stop price,
      // the TP price and the risk distance all live in those globals, and the replay needs
      // every one of them. It resolves later (it usually needs bars that do not exist yet),
      // then posts an update against this same ticket.
      if(haveDetail)
        {
         double slPips=GlobalVariableGet(sk+"sl");
         double tpPx  =GlobalVariableCheck(sk+"tpx")?GlobalVariableGet(sk+"tpx"):0.0;
         double lastSL=GlobalVariableCheck(sk+"lsl")?GlobalVariableGet(sk+"lsl"):0.0;
         datetime beT =GlobalVariableCheck(sk+"bet")
                       ?(datetime)(long)GlobalVariableGet(sk+"bet") : (datetime)0;
         PM_Queue(posId,sym,dirIn,entryPrice,lastSL,tpPx,slPips,openT,closeT,pnl,beT);
        }

      if(haveDetail)
        {
         GlobalVariableDel(sk+"sl");  GlobalVariableDel(sk+"risk");
         GlobalVariableDel(sk+"tpr"); GlobalVariableDel(sk+"tpp");
         GlobalVariableDel(sk+"mfe");
         GlobalVariableDel(sk+"tpx"); GlobalVariableDel(sk+"lsl");
         GlobalVariableDel(sk+"bet");
        }
      return true;
     }
   return false;
  }

//==================================================================
//  LIVE SESSION STATUS  (private, ephemeral - open/close events)
//==================================================================
// Fire-and-forget POST to the live-trade edge function.
bool LivePost(string json)
  {
   char post[]; StringToCharArray(json,post,0,StringLen(json),CP_UTF8);
   char result[]; string rh;
   string headers="Content-Type: application/json\r\nAuthorization: Bearer "+SYNC_KEY+"\r\n";
   ResetLastError();
   int code=WebRequest("POST",InpLiveURL,headers,5000,post,result,rh);
   if(code==-1)
     {
      int err=GetLastError();
      if(err==4060)
         PrintFormat("Live status: '%s' not allowed. Add it under Tools > Options > Expert Advisors > Allow WebRequest.",InpLiveURL);
      else
         PrintFormat("Live status: WebRequest failed err=%d (will retry).",err);   // e.g. timeout on an edge-function cold start
      return false;
     }
   if(code!=200) PrintFormat("Live status: HTTP %d (will retry).",code);           // 403 unknown-token, 5xx, etc. - was silent before v4.2
   return (code==200);
  }
// Queue an event (built the moment it happens); OnTimer sends it - never blocks trading.
void LiveEnqueue(string json)
  {
   if(StringLen(g_syncTokenEff)==0 || StringLen(json)==0) return;
   int n=ArraySize(g_liveQueue); ArrayResize(g_liveQueue,n+1); g_liveQueue[n]=json;
   ArrayResize(g_liveTries,n+1); g_liveTries[n]=0;
  }
// Drop the head of both parallel arrays (event + its retry counter).
void LiveDequeue0()
  {
   int n=ArraySize(g_liveQueue);
   if(n<=0) return;
   for(int i=1;i<n;i++) g_liveQueue[i-1]=g_liveQueue[i];
   ArrayResize(g_liveQueue,n-1);
   int m=ArraySize(g_liveTries);
   if(m>0){ for(int i=1;i<m;i++) g_liveTries[i-1]=g_liveTries[i]; ArrayResize(g_liveTries,m-1); }
  }
// v4.2: retry the head event on failure instead of discarding it. Sync self-heals via
// SyncCatchUp() rescanning history; live events are ephemeral and have no such rescan, so
// without in-queue retry a single dropped POST (blip / edge-function cold start) lost the
// card forever - silently. Now we keep it at the front and try again next tick, up to 6
// attempts (~6s, covering a cold start), only giving up - with a log - after that.
void LiveFlush(int maxN)
  {
   int done=0;
   while(ArraySize(g_liveQueue)>0 && done<maxN)
     {
      if(LivePost(g_liveQueue[0]))
        {
         LiveDequeue0();
         done++;
         continue;
        }
      if(ArraySize(g_liveTries)>0) g_liveTries[0]++;
      if(ArraySize(g_liveTries)==0 || g_liveTries[0]>=6)
        {
         PrintFormat("Live status: giving up after retries: %s",g_liveQueue[0]);
         LiveDequeue0();
        }
      return;   // preserve order; retry the same event on the next timer tick
     }
  }
// v4.3: re-announce every currently-open position as an "open" event. The app's live feed is
// ephemeral - it's deleted when a session ends - and the EA otherwise only announces a trade at
// the instant of entry, so a position that was already open when the feed reset never reappears.
// Re-sending "open" is idempotent (server keys on ticket), so this simply repaints the active
// card. Throttled from OnTimer; only currently-open positions are sent, never closed ones.
// v9.26 (29 Dec 2026, Nestor: "can we create nudges for manually closed trades and anything done manually too"): the account's pending
// orders, looked at once a second. One placed, moved (3 s after it was let go), cancelled or expired - by hand in MT5, on its phone app, from
// Session Terminal or by the EA - is an "order" event. What is already there when the EA starts is only noted, a filled order is told by its
// trade ("open"), and a Follow's orders are its Lead's. One chart of the account speaks (RuCloser); every chart keeps the list.
struct OrdSeen { ulong tk; string sym; string kind; double px; double told; double lots; int dg; uint at; int gone; bool here; };
OrdSeen g_ordSeen[]; bool g_ordInit=false; long g_ordLogin=0;
string OrdKind(long ty)
  {
   if(ty==ORDER_TYPE_BUY_LIMIT)  return "buy_limit";
   if(ty==ORDER_TYPE_SELL_LIMIT) return "sell_limit";
   if(ty==ORDER_TYPE_BUY_STOP)   return "buy_stop";
   if(ty==ORDER_TYPE_SELL_STOP)  return "sell_stop";
   if(ty==ORDER_TYPE_BUY_STOP_LIMIT)  return "buy_stop_limit";
   if(ty==ORDER_TYPE_SELL_STOP_LIMIT) return "sell_stop_limit";
   return "";
  }
void OrdTell(const OrdSeen &o,string act,double px)
  {
   if(!RuCloser()) return;
   LiveEnqueue(StringFormat("{\"event\":\"order\",\"token\":\"%s\",\"ticket\":%I64u,\"login\":\"%I64d\",\"symbol\":\"%s\",\"act\":\"%s\",\"kind\":\"%s\",\"price\":%s,\"lots\":%s,\"digits\":%d}",
                            g_syncTokenEff,o.tk,AccountInfoInteger(ACCOUNT_LOGIN),JsonSafe(o.sym),act,o.kind,DoubleToString(px,o.dg),DoubleToString(o.lots,2),o.dg));
  }
void OrdTick()
  {
   long lg=AccountInfoInteger(ACCOUNT_LOGIN);
   if(StringLen(g_syncTokenEff)==0 || g_copyRole==CR_FOLLOW || lg<=0 || lg!=g_ordLogin){ ArrayResize(g_ordSeen,0); g_ordInit=false; g_ordLogin=lg; return; }
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return;
   uint now=GetTickCount();
   for(int i=ArraySize(g_ordSeen)-1;i>=0;i--) g_ordSeen[i].here=false;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong tk=OrderGetTicket(i); if(tk==0 || !OrderSelect(tk)) continue;
      string kind=OrdKind(OrderGetInteger(ORDER_TYPE)); if(kind=="") continue;
      if(InpCopyMagic!=InpMagic && OrderGetInteger(ORDER_MAGIC)==InpCopyMagic) continue;
      double px=OrderGetDouble(ORDER_PRICE_OPEN);
      int at=-1;
      for(int k=ArraySize(g_ordSeen)-1;k>=0;k--) if(g_ordSeen[k].tk==tk){ at=k; break; }
      if(at<0)
        {
         long st=OrderGetInteger(ORDER_STATE); if(st!=ORDER_STATE_PLACED && st!=ORDER_STATE_PARTIAL) continue;   // on its way to the broker: next second
         at=ArraySize(g_ordSeen); ArrayResize(g_ordSeen,at+1,16);
         g_ordSeen[at].tk=tk; g_ordSeen[at].sym=OrderGetString(ORDER_SYMBOL); g_ordSeen[at].kind=kind; g_ordSeen[at].px=px; g_ordSeen[at].told=px;
         g_ordSeen[at].lots=OrderGetDouble(ORDER_VOLUME_CURRENT); g_ordSeen[at].dg=(int)SymbolInfoInteger(g_ordSeen[at].sym,SYMBOL_DIGITS); g_ordSeen[at].at=now;
         if(g_ordInit && (long)TimeCurrent()-(long)OrderGetInteger(ORDER_TIME_SETUP)<=120) OrdTell(g_ordSeen[at],"placed",px);
        }
      else
        {
         double half=SymbolInfoDouble(g_ordSeen[at].sym,SYMBOL_POINT)*0.5;
         if(MathAbs(px-g_ordSeen[at].px)>half){ g_ordSeen[at].px=px; g_ordSeen[at].at=now; }
         if(MathAbs(px-g_ordSeen[at].told)>half && now-g_ordSeen[at].at>=3000){ g_ordSeen[at].told=px; OrdTell(g_ordSeen[at],"moved",px); }
        }
      g_ordSeen[at].here=true; g_ordSeen[at].gone=0;
     }
   for(int i=ArraySize(g_ordSeen)-1;i>=0;i--)
     {
      if(g_ordSeen[i].here) continue;
      long st=HistoryOrderSelect(g_ordSeen[i].tk) ? HistoryOrderGetInteger(g_ordSeen[i].tk,ORDER_STATE) : -1;
      bool over=(st==ORDER_STATE_CANCELED || st==ORDER_STATE_EXPIRED || st==ORDER_STATE_FILLED || st==ORDER_STATE_REJECTED);
      if(!over && ++g_ordSeen[i].gone<30) continue;   // its end is not in the history yet
      if(st==ORDER_STATE_CANCELED) OrdTell(g_ordSeen[i],"cancelled",g_ordSeen[i].px);
      if(st==ORDER_STATE_EXPIRED)  OrdTell(g_ordSeen[i],"expired",g_ordSeen[i].px);
      ArrayRemove(g_ordSeen,i,1);
     }
   g_ordInit=true;
  }
void LiveReannounceOpen()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   int total=PositionsTotal();
   for(int i=0;i<total;i++)
     {
      ulong pos=PositionGetTicket(i);
      if(pos==0 || !PositionSelectByTicket(pos)) continue;
      ulong  posid=(ulong)PositionGetInteger(POSITION_IDENTIFIER);   // matches DEAL_POSITION_ID used at entry
      long   ptype=PositionGetInteger(POSITION_TYPE);
      string dir  =(ptype==POSITION_TYPE_BUY)?"long":"short";
      string sym  =PositionGetString(POSITION_SYMBOL);
      // v8.6: size + risk at the current stop, so a manual trade's risk arrives once its stop is set.
      string size =LiveSizeJson(sym,(ptype==POSITION_TYPE_BUY)?1:-1,PositionGetDouble(POSITION_VOLUME),
                                PositionGetDouble(POSITION_PRICE_OPEN),PositionGetDouble(POSITION_SL),0.0);
      LiveEnqueue(StringFormat("{\"event\":\"open\",\"token\":\"%s\",\"ticket\":%I64u,\"symbol\":\"%s\",\"direction\":\"%s\"%s}",
                               g_syncTokenEff,posid,sym,dir,size));
      LiveCheckBE(pos);   // v8.86: a stop moved to break-even while the EA was off, or a missed change
     }
  }
// v8.6: the EA's own settings, so Session Terminal always knows your risk, stop limits, take profit,
// break-even and daily trade cap as they are RIGHT NOW - and can say so when you loosen one mid-
// session. A change is sent once the values have been still for 3 seconds (a number half-typed
// into the panel never goes out), and the whole snapshot again every 5 minutes as a backstop:
// the server only logs a CHANGE, so the repeat costs nothing. Keyed by account login + chart symbol.
string   g_setSig="";      // settings last sent
string   g_setPend="";     // settings seen changing, waiting to settle
datetime g_setPendAt=0;
datetime g_setAt=0;
double   g_setBal=-1.0;   // v9.23: the balance last reported
string LiveSettingsBody()
  {
   int du=DistUnitFor(_Symbol);
   string unit=(du==DU_TICKS)?"ticks":(UnitReadsAsPoints(_Symbol)?"points":"pips");   // as the panel words it (v8.93: points on 2-decimal gold)
   string rm=(g_riskMode==RISK_PERCENT)?"percent":((g_riskMode==RISK_FIXED_LOT)?"lots":"amount");
   string b=StringFormat("\"risk_mode\":\"%s\",\"risk_percent\":%s,\"risk_amount\":%s,\"fixed_lot\":%s",
                         rm,DoubleToString(g_riskPercent,2),DoubleToString(g_riskAmount,2),DoubleToString(g_fixedLot,2));
   b+=StringFormat(",\"sl_min\":%s,\"sl_max\":%s,\"unit\":\"%s\"",
                   DoubleToString(g_minSL,2),DoubleToString(g_maxSL,2),unit);
   b+=StringFormat(",\"tp_on\":%s,\"tp_mode\":\"%s\",\"tp_value\":%s,\"tp_close_pct\":%s",
                   g_tpOn[0]?"true":"false",(g_tpMode==TP_BY_RR)?"rr":"pips",DoubleToString(g_tpVal[0],2),DoubleToString(g_tpPct[0],1));
   b+=StringFormat(",\"be_on\":%s,\"be_trigger_r\":%s,\"be_offset\":%s,\"be_offset_mode\":\"%s\",\"max_trades_day\":%d",
                   g_useBE?"true":"false",DoubleToString(g_beRR,2),DoubleToString(g_beOffset,2),(g_beOffMode==BEOFF_BY_RR)?"rr":"pips",g_maxTradesDay);
   string pcs="";                                   // v8.87: "50/25" - the partial-close shares in force
   for(int i=0;i<g_pcCount;i++) pcs+=(i>0?"/":"")+DoubleToString(g_pcPct[i],0);
   b+=StringFormat(",\"partials\":\"%s\"",pcs);
   b+=CpSettingsJson();   // v8.83: so Session Terminal counts a Lead's trade and its copies as ONE trade
   return b;
  }
void LiveSettingsTick()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   string body=LiveSettingsBody();
   datetime now=TimeCurrent();
   if(body!=g_setSig)
     {
      if(body!=g_setPend){ g_setPend=body; g_setPendAt=now; return; }   // still changing: wait
      if(now-g_setPendAt<3) return;                                     // settled for 3s: send
     }
   else if(MathAbs(AccountInfoDouble(ACCOUNT_BALANCE)-g_setBal)>=0.005){ if(now-g_setAt<3) return; }   // v9.23: the balance moved: told, not left for the backstop
   else if(now-g_setAt<(CpFirstDeposit()>0 ? 300 : 60)) return;         // unchanged: backstop only (v9.22: sooner while the first deposit isn't in yet)
   g_setSig=body; g_setPend=body; g_setAt=now; g_setBal=AccountInfoDouble(ACCOUNT_BALANCE);
   // The money one trade risks right now - a % setting follows the balance. Shown by the app,
   // never counted as a change (the server ignores it when comparing).
   double riskNow=(g_riskMode==RISK_PERCENT) ? CurrentBalance()*g_riskPercent/100.0
                 : ((g_riskMode==RISK_AMOUNT) ? g_riskAmount : 0.0);
   LiveEnqueue(StringFormat("{\"event\":\"settings\",\"token\":\"%s\",\"login\":\"%I64d\",\"symbol\":\"%s\",\"ea_version\":\"9.28\",\"settings\":{%s,\"risk_money\":%s,\"trades_today\":%d,\"currency\":\"%s\",\"cloud\":%s,\"company\":\"%s\",\"server\":\"%s\",\"start_bal\":%s,\"bal\":%s,\"dep_total\":%s}}",
                            g_syncTokenEff,AccountInfoInteger(ACCOUNT_LOGIN),_Symbol,body,DoubleToString(riskNow,2),g_tradesToday,AccountInfoString(ACCOUNT_CURRENCY),g_inCloud?"true":"false",
                            JsonSafe(AccountInfoString(ACCOUNT_COMPANY)),JsonSafe(AccountInfoString(ACCOUNT_SERVER)),DoubleToString(CpFirstDeposit(),2),   // v9.12: the Accounts tab's "Read from MT5" line
                            DoubleToString(g_setBal,2),DoubleToString(CpDepositsTotal(),2)));   // v9.23: a connected account's balance is MT5's own (ACCOUNT_BALANCE, never the risk override), and its top-ups
  }
// v8.86 (Nestor, 2 Oct 2026: "nudges for when my trade gets moved to BE, TP hit, SL hit, taken out for BE"):
// why a position closed - the broker's stop loss, take profit or stop out, by hand, or by the EA.
string LiveCloseReason(ulong deal)
  {
   long r=HistoryDealGetInteger(deal,DEAL_REASON);
   if(r==DEAL_REASON_SL)     return "sl";
   if(r==DEAL_REASON_TP)     return "tp";
   if(r==DEAL_REASON_SO)     return "so";
   if(r==DEAL_REASON_EXPERT) return "ea";
   if(r==DEAL_REASON_CLIENT || r==DEAL_REASON_MOBILE || r==DEAL_REASON_WEB) return "manual";
   return "other";
  }
// v8.86: the stop has reached the entry (moved to break-even by the EA, or dragged there by hand).
// v8.87 (Nestor, 2 Oct 2026: "1 alert per trailed stop"): every further move into profit is announced too - by
// the trailing ladder, break-even or a drag by hand - as an "sl" event carrying what is now locked in: in R (from
// the stop the trade was taken with, when the EA stamped it) and in money (at the new stop, before costs).
// A move smaller than a tenth of an R (or a pip, when R is unknown) is not a step. Called when a position's stop
// changes, and from the 20s re-announce as a backstop; the server keeps the furthest stop it was told about, so
// a repeat after a restart changes nothing.
void LiveCheckBE(ulong posTicket)
  {
   if(StringLen(g_syncTokenEff)==0 || posTicket==0 || !PositionSelectByTicket(posTicket)) return;
   double sl=PositionGetDouble(POSITION_SL), op=PositionGetDouble(POSITION_PRICE_OPEN);
   if(sl<=0 || op<=0) return;
   string sym=PositionGetString(POSITION_SYMBOL);
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT);
   bool buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
   int  d=buy?1:-1;
   if((sl-op)*d < -pt*0.5) return;                              // still behind the entry
   ulong posid=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   double rpx=RecallRisk(posTicket);                            // the stop distance the trade was taken with
   double minStep=(rpx>0) ? rpx*0.1 : SymbolPipFor(sym);
   int at=-1;
   for(int i=0;i<ArraySize(g_lockTk);i++) if(g_lockTk[i]==posid){ at=i; break; }
   if(at>=0 && (sl-g_lockSl[at])*d < minStep-pt*0.5) return;   // not a step further than the last one announced
   if(at<0)
     {
      int n=ArraySize(g_lockTk);
      if(n>=200){ for(int i=1;i<n;i++){ g_lockTk[i-1]=g_lockTk[i]; g_lockSl[i-1]=g_lockSl[i]; } n--; }
      ArrayResize(g_lockTk,n+1); ArrayResize(g_lockSl,n+1); g_lockTk[n]=posid; at=n;
     }
   g_lockSl[at]=sl;
   int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   double lockR=(rpx>0) ? (sl-op)*d/rpx : 0.0, lockM=0.0;
   if(!OrderCalcProfit(buy?ORDER_TYPE_BUY:ORDER_TYPE_SELL,sym,PositionGetDouble(POSITION_VOLUME),op,sl,lockM)) lockM=0.0;
   LiveEnqueue(StringFormat("{\"event\":\"sl\",\"token\":\"%s\",\"ticket\":%I64u,\"login\":\"%I64d\",\"symbol\":\"%s\",\"direction\":\"%s\",\"sl\":%s,\"lock_r\":%s,\"lock_money\":%s}",
                            g_syncTokenEff,posid,AccountInfoInteger(ACCOUNT_LOGIN),sym,buy?"long":"short",
                            DoubleToString(sl,dg),DoubleToString(lockR,2),DoubleToString(lockM,2)));
  }
// v8.87: part of a position closed (the partial-close ladder, a partial by hand, Risk-off half) - one
// "partial" event per closing deal: the share of the ORIGINAL size, the R it closed at (when the EA
// stamped the entry stop), and the money it banked (profit + swap + commission of that deal).
void LivePartial(ulong deal,ulong posId)
  {
   if(StringLen(g_syncTokenEff)==0 || deal==0) return;
   double vol=HistoryDealGetDouble(deal,DEAL_VOLUME), px=HistoryDealGetDouble(deal,DEAL_PRICE);
   double pnl=HistoryDealGetDouble(deal,DEAL_PROFIT)+HistoryDealGetDouble(deal,DEAL_SWAP)+HistoryDealGetDouble(deal,DEAL_COMMISSION);
   if(!PositionSelectByTicket(posId)) return;
   string sym=PositionGetString(POSITION_SYMBOL);
   bool buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
   double op=PositionGetDouble(POSITION_PRICE_OPEN), left=PositionGetDouble(POSITION_VOLUME);
   double rpx=RecallRisk((ulong)PositionGetInteger(POSITION_TICKET));
   double orig=OrigVolume(posId); if(orig<vol+left-1e-9) orig=vol+left;
   double pct=(orig>0) ? vol/orig*100.0 : 0.0, r=(rpx>0) ? (px-op)*(buy?1:-1)/rpx : 0.0;
   LiveEnqueue(StringFormat("{\"event\":\"partial\",\"token\":\"%s\",\"ticket\":%I64u,\"deal\":%I64u,\"login\":\"%I64d\",\"symbol\":\"%s\",\"direction\":\"%s\",\"lots\":%s,\"left\":%s,\"pct\":%s,\"r\":%s,\"pnl\":%s}",
                            g_syncTokenEff,posId,deal,AccountInfoInteger(ACCOUNT_LOGIN),sym,buy?"long":"short",
                            DoubleToString(vol,2),DoubleToString(left,2),DoubleToString(pct,1),DoubleToString(r,2),DoubleToString(pnl,2)));
  }
// v8.88 (Nestor, 2 Oct 2026: the trade card's ball should "move live with real price action", every 5 seconds):
// each open trade on this chart's symbol sends its running result - R from the entry stop, money, where the stop and
// the target sit in R, and the partial-close / trailing ladders - at most every 5 s and only when price has moved a
// twentieth of an R (a pip when R is unknown; since 8.89, whenever the price or the forming candle changed at all).
// A stop, target or ladder change goes at once. It is a direct database
// call (st_live_tick, checked by the sync token), not the live-trade function, and it never joins the live queue:
// the real events go first, and a failed tick is simply skipped for 5 s. Follow accounts send nothing (the Lead's
// trade is the card).
string LiveTickNum(double v,int d){ return (v==EMPTY_VALUE) ? "null" : DoubleToString(v,d); }
// "P:1.00:50:0|T:1.50:0.50:1|B:1.82:0.11:0" - each partial-close step (trigger in R, % of the size, done), trailing step
// (trigger in R, where it moves the stop in R, done) and the BE line (below).
string LiveLadder(double op,int d,double rpx)
  {
   if(rpx<=0) return "";
   string s="";
   // v8.97 (Nestor, 16 Oct 2026: "can this display where the BE line is?"): the break-even line while it waits - where
   // it sits in R (dragged or not) and where it moves the stop in R. Sent only while armed, so it goes from the app's
   // chart the moment the stop has moved, as the line does on this chart. The tick's signature carries the ladder, so a
   // drag reaches the app within a second.
   if(g_useBE && g_beArmed && g_beTrigger>0 && g_beDir==d)
      s+="B:"+DoubleToString((g_beTrigger-op)*d/rpx,2)+":"+DoubleToString(BEOffsetPx(rpx)/rpx,2)+":0";
   for(int i=0;i<g_pcCount && i<PC_MAX;i++)
     {
      if(g_pcTrig[i]<=0) continue;
      s+=(StringLen(s)>0?"|":"")+"P:"+DoubleToString((g_pcTrig[i]-op)*d/rpx,2)+":"+DoubleToString(g_pcPct[i],0)+":"+(g_pcFired[i]?"1":"0");
     }
   for(int i=0;i<g_tsCount && i<TS_MAX;i++)
     {
      if(g_tsTrig[i]<=0) continue;
      s+=(StringLen(s)>0?"|":"")+"T:"+DoubleToString((g_tsTrig[i]-op)*d/rpx,2)+":"+DoubleToString(TrailDestPx(i,rpx)/rpx,2)+":"+(g_tsFired[i]?"1":"0");
     }
   return s;
  }
bool LiveRpcPost(string fn,string body)
  {
   int p=StringFind(InpLiveURL,"/functions/");
   if(p<0) return false;
   string url=StringSubstr(InpLiveURL,0,p)+"/rest/v1/rpc/"+fn;
   char post[]; StringToCharArray(body,post,0,StringLen(body),CP_UTF8);
   char res[]; string rh;
   string hdr="Content-Type: application/json\r\napikey: "+SYNC_KEY+"\r\n";
   ResetLastError();
   int code=WebRequest("POST",url,hdr,1500,post,res,rh);
   if(code==-1 && GetLastError()==4060)
     {
      g_tickOff=true;
      PrintFormat("Live P/L: '%s' is not allowed. Add the whole address (https://...supabase.co) under Tools > Options > Expert Advisors > Allow WebRequest.",url);
     }
   return (code==200);
  }
bool LiveTickPost(string body){ return LiveRpcPost("st_live_tick",body); }
// v8.89 (Nestor: "just display the timeframe the trade was executed in"): the chart's timeframe when the EA first saw the
// trade, stamped once and held like the entry risk (a GlobalVariable under the same "R" prefix, so PurgeEntryRisk clears it
// when the symbol goes flat) - a restart or a later change of the chart's timeframe does not move it.
string TradeTfKey(ulong posid){ return StateKey("RTF"+IntegerToString((long)posid)); }
ENUM_TIMEFRAMES TradeTf(ulong posid)
  {
   string k=TradeTfKey(posid);
   if(GlobalVariableCheck(k)) return (ENUM_TIMEFRAMES)(int)GlobalVariableGet(k);
   GlobalVariableSet(k,(double)_Period);
   return (ENUM_TIMEFRAMES)_Period;
  }
// "M1", "M5", "M15", "H1", "H4", "D1", "W1", "MN1" - the name the candles are filed under
string TfName(ENUM_TIMEFRAMES tf)
  {
   int s=PeriodSeconds(tf);
   if(s>=2592000) return "MN1";
   if(s>=604800)  return "W1";
   if(s>=86400)   return "D"+IntegerToString(s/86400);
   if(s>=3600)    return "H"+IntegerToString(s/3600);
   return "M"+IntegerToString(s>=60 ? s/60 : 1);
  }
string LiveBarStr(datetime t,double o,double h,double l,double c)
  {
   long tu=(long)t-SrvOffAt(t);
   return IntegerToString(tu)+","+DoubleToString(o,_Digits)+","+DoubleToString(h,_Digits)+","+DoubleToString(l,_Digits)+","+DoubleToString(c,_Digits);
  }
// One open position's live figures, read the same way for the database row and for the live line (v8.98).
// The position must be selected (PositionSelectByTicket).
struct LiveTk
  {
   ulong    posid;
   double   px, r, pnl, slr, tpr, bid, op, rpx, spr, sl, tp;
   string   lad, bar, lv;
   datetime bt;
  };
void LiveTickRead(ulong tk,LiveTk &t)
  {
   long mg=PositionGetInteger(POSITION_MAGIC);
   t.posid=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   bool buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
   int d=buy?1:-1;
   t.op=PositionGetDouble(POSITION_PRICE_OPEN); t.sl=PositionGetDouble(POSITION_SL); t.tp=ShownTP((ulong)PositionGetInteger(POSITION_TICKET),PositionGetDouble(POSITION_TP));   // v9.16: the aim
   t.px=buy ? SymbolInfoDouble(_Symbol,SYMBOL_BID) : SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   t.pnl=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
   t.rpx=RecallRisk(tk);
   if(t.rpx<=0 && t.sl>0 && (t.op-t.sl)*d>0) t.rpx=(t.op-t.sl)*d;              // not stamped (a trade by hand): its stop while behind the entry
   t.r  =(t.rpx>0) ? (t.px-t.op)*d/t.rpx : EMPTY_VALUE;
   t.slr=(t.rpx>0 && t.sl>0) ? (t.sl-t.op)*d/t.rpx : EMPTY_VALUE;
   t.tpr=(t.rpx>0 && t.tp>0) ? (t.tp-t.op)*d/t.rpx : EMPTY_VALUE;
   t.lad=(mg==InpMagic) ? LiveLadder(t.op,d,t.rpx) : "";
   // v8.89: the live chart - the chart's price (bid, like MT5's own candles) and the forming candle on the timeframe the
   // trade was taken on ("t,o,h,l,c,seconds")
   t.bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   // v8.90 (Nestor, 5 Oct 2026: "where is ... the spread?"): the spread in price (ask - bid), on the same tick - no extra call.
   // Needs the 13-argument st_live_tick (supabase/live_spread.sql, applied 5 Oct 2026); 8.89 keeps the 12-argument one.
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   t.spr=(ask>0 && t.bid>0 && ask>=t.bid) ? ask-t.bid : EMPTY_VALUE;
   ENUM_TIMEFRAMES ttf=TradeTf(t.posid);
   t.bt=iTime(_Symbol,ttf,0);
   t.bar=(t.bt>0) ? LiveBarStr(t.bt,iOpen(_Symbol,ttf,0),iHigh(_Symbol,ttf,0),iLow(_Symbol,ttf,0),iClose(_Symbol,ttf,0))+","+IntegerToString(PeriodSeconds(ttf)) : "";
   t.lv=DoubleToString(t.sl,_Digits)+"|"+DoubleToString(t.tp,_Digits)+"|"+t.lad;   // the levels: stop, target, ladder
  }
// The positions Session Terminal shows a card for: this chart's symbol, not a copy (the Lead's trade is the card).
bool LiveTickMine()
  {
   if(PositionGetString(POSITION_SYMBOL)!=_Symbol) return false;
   long mg=PositionGetInteger(POSITION_MAGIC);
   if(InpCopyMagic!=InpMagic && mg==InpCopyMagic) return false;
   return true;
  }

//==================================================================
//  THE LIVE LINE  (v8.98)
//==================================================================
// Nestor, 17 Oct 2026: "build the live connection" and "make the candle reading from 2 seconds to live reading so price
// action is exactly the same as MT5". While this chart has an open trade, the EA keeps ONE connection open to Supabase
// Realtime (a WebSocket over the terminal's own sockets, port 443, no DLL) and joins a broadcast channel named from the
// sync token (sha-256: the name gives nothing away and cannot be found without the token). While a Session Terminal
// window shows the trade it says "watch" (every 15 s, "unwatch" when it goes), and only then does the EA stream the
// trade's figures - the price, MT5's own forming candle (open / high / low / close) and the levels - once a second when
// they change (LW_STREAM_MS; Nestor chose 1 a second over 4: Supabase counts every message sent AND every one received,
// and on the Free plan a used-up allowance stops the whole app). The database row then needs only a level change and a
// refresh every 30 s (for a reload, the phone and older windows), instead of every 2 s. Without the line - MT5 refusing
// the address, no network, the tester, the daily brake below - everything works exactly as 8.97 did, through the database
// every 2 s.
// The safety brake (Nestor, 17 Oct 2026: "build the safety break"): each MT5 account streams at most LW_DAY_SENDS
// updates a UTC day - 3 hours of a market that moves every second - counted across all its charts in a terminal global
// variable. Then the EA tells the app ("brake"), closes the line and the chart is back on the 2-second updates until
// midnight UTC, so no member, however long they watch, can use up the shared allowance.
// The address is the one already in Tools > Options > Expert Advisors > Allow WebRequest for Session Terminal; the
// terminal checks sockets against the same list.
// v9.00 (Nestor, 17 Oct 2026: "build live charts now"): the line stays up while MT5 is connected, trade or not. The app's
// "watch" carries the speed (ms) and, from Live Charts, the symbol it shows (sym): the EA streams that symbol's price and
// forming 1-minute candle ("px") as well as its trades' figures ("tick"), answers "who" with "hi" (its version, symbol and
// digits) and "hist" with the chart's last closed 1-minute candles ("bars", up to LW_HIST_MAX, LW_HIST_PART a message).
#define LW_HOST       "figozyxoyobixadhqewr.supabase.co"
// v9.00 (Nestor, 18 Oct 2026: "relay first"): Session Terminal's own relay - the same messages over a flat-cost server, so the
// price can go out on every tick (at most LW_RELAY_MS apart) all day while a window shows it. Tried first; Supabase is the
// fallback (not allowed in MT5's list yet, or not answering), and is tried again for the relay after LW_RELAY_RETRY.
#define LW_RELAY      "live.sessionterminal.com"   // the relay's address (Railway, 18 Oct 2026); empty: Supabase only
#define LW_RELAY_MS   100        // on the relay: up to 10 a second, in the session or not, trade or not
#define LW_RELAY_RETRY 120000    // a relay that failed is tried again after 2 minutes (v9.13: was 30)
// v9.00 (Nestor, 17 Oct 2026, Live Charts): the app says how fast in its "watch" - "2 updates a second in session ... With
// a trade open: once every 2 seconds. Outside your session: every 5 seconds." The fastest any window asked for in the last
// 45 s wins; an app from before 9.00 says nothing and gets every 2 s.
#define LW_FAST_MS    500        // in the member's session with no trade open: 2 a second
#define LW_MID_MS     2000       // a trade open (or an older app): every 2 seconds
#define LW_SLOW_MS    5000       // outside the session: every 5 seconds
#define LW_DAY_SENDS  300000     // the safety brake: Supabase live updates per MT5 account per UTC day (v9.13: was 30000 - at every tick
                                 // that is about 8-16 hours of a busy market; the relay has none)
#define LW_HIST_MAX   1500       // the most 1-minute candles one Live Charts ask gets back (25 hours)
#define LW_HIST_PART  300        // candles per message
#define LW_HIST_TF_MAX  5000     // v9.01: the most candles of another timeframe one ask gets back (D1: about 20 years)
#define LW_HIST_TF_PART 1000     // v9.01: ...and to a message (about 55 KB)
#define LW_WATCH_MS   45000      // a "watch" holds for 45 s (the app repeats it every 15 s)
#define LW_LINGER_MS  120000     // the line stays up 2 minutes after the last trade on this chart closed
int    g_lw=INVALID_HANDLE;      // the socket
int    g_lwState=0;              // 0 closed, 1 upgrade sent, 2 join sent, 3 joined
uint   g_lwAt=0;                 // when the current state began (GetTickCount)
uint   g_lwRx=0;                 // last time anything arrived
uint   g_lwHb=0;                 // last heartbeat sent
uint   g_lwFailAt=0, g_lwWait=0; // after a failure: wait g_lwWait ms from g_lwFailAt
int    g_lwFails=0;
bool   g_lwOff=false;            // the terminal does not allow the address: off until the EA restarts
bool   g_ceInitDue=false;         // v9.15: Trade Replay's start-up exports still to run (after the live line)
uint   g_eaStartMs=0;            // v9.14: when this EA started (GetTickCount) - Replay history waits for the live line, at most 20 s
uint   g_lwWatchAt=0;            // last "watch" heard
uint   g_lwFastAt=0, g_lwMidAt=0; // v9.00: last "watch" asking for 2 a second / every 2 s (none: every 5 s)
uint   g_lwSymAt=0;              // v9.00: last "watch" naming this chart's symbol (Live Charts shows it)
bool   g_lwRelay=false;          // v9.00: the line is on the relay (else Supabase)
uint   g_lwRelayNoAt=0;          // the relay failed at: Supabase until LW_RELAY_RETRY has passed
int    g_lwRelayFails=0;
string g_lwHost="";              // the host of the line now
uint   g_lwPxMs=0; string g_lwPxKey="";   // v9.00: the symbol's last price sent, and what it was
uint   g_lwUseAt=0;              // last time this chart had a trade the card shows
uint   g_lwPosAt=0; bool g_lwPos=false;   // that check, once a second
int    g_lwRef=1;
string g_lwTopic="";
uchar  g_lwIn[];                 // bytes received that are not yet a whole message
ulong  g_lwTk[]; uint g_lwMs[]; string g_lwKey[];   // per position: last streamed, and what it was

bool LwJoined(){ return g_lw!=INVALID_HANDLE && g_lwState==3; }
// the relay, unless it has no address or failed in the last 30 minutes
bool LwRelayWanted(){ return StringLen(LW_RELAY)>0 && (g_lwRelayNoAt==0 || GetTickCount()-g_lwRelayNoAt>=LW_RELAY_RETRY); }
// The daily brake: today's count of live updates for this MT5 account, shared by all its charts in this terminal.
string g_lwDay="", g_lwBrakeSaid="";
string LwDayKey(){ return "STLW"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+g_lwDay; }
bool LwBraked()
  {
   string d=TimeToString(TimeGMT(),TIME_DATE);
   if(d!=g_lwDay)
     {
      if(StringLen(g_lwDay)>0) GlobalVariableDel(LwDayKey());   // yesterday's count goes
      g_lwDay=d;
     }
   string k=LwDayKey();
   return GlobalVariableCheck(k) && GlobalVariableGet(k)>=LW_DAY_SENDS;
  }
void LwCount()
  {
   if(g_lwRelay) return;   // the relay costs nothing per message: no brake there
   string k=LwDayKey();
   GlobalVariableSet(k,(GlobalVariableCheck(k) ? GlobalVariableGet(k) : 0.0)+1.0);
  }
bool LwWatched(){ return LwJoined() && g_lwWatchAt!=0 && GetTickCount()-g_lwWatchAt<LW_WATCH_MS; }
string LwRef(){ g_lwRef++; return IntegerToString(g_lwRef); }
// "realtime:stl-" + the first 16 bytes of sha-256("st-live:" + token), in hex - the app works out the same name
string LwTopic()
  {
   string src="st-live:"+g_syncTokenEff;
   uchar data[], key[], hash[];
   StringToCharArray(src,data,0,StringLen(src),CP_UTF8);
   if(CryptEncode(CRYPT_HASH_SHA256,data,key,hash)<16) return "";
   string s="";
   for(int i=0;i<16;i++) s+=StringFormat("%02x",hash[i]);
   return "realtime:stl-"+s;
  }
void LwClose()
  {
   if(g_lw!=INVALID_HANDLE) SocketClose(g_lw);   // the server sees the line go; nothing is waiting on it
   g_lw=INVALID_HANDLE; g_lwState=0; g_lwWatchAt=0; ArrayResize(g_lwIn,0);
  }
void LwDrop(string why)
  {
   bool was=(g_lwState==3);
   if(g_lw!=INVALID_HANDLE) SocketClose(g_lw);
   g_lw=INVALID_HANDLE; g_lwState=0; g_lwWatchAt=0; ArrayResize(g_lwIn,0);
   g_lwFails++; g_lwFailAt=GetTickCount();
   g_lwWait=(g_lwFails<=1) ? 5000 : (g_lwFails<=3 ? 15000 : (g_lwFails<=6 ? 60000 : 300000));
   // the relay failing twice in a row: Supabase at once, the relay again in 30 minutes
   if(g_lwRelay && !was && ++g_lwRelayFails>=2){ g_lwRelayNoAt=GetTickCount(); if(g_lwRelayNoAt==0) g_lwRelayNoAt=1; g_lwRelayFails=0; g_lwWait=1000;
      Print("Live line: the relay is not answering - using Supabase (every 2 s) and trying the relay again in 30 minutes."); }
   if(was || g_lwFails==1 || g_lwFails%10==0)
      PrintFormat("Live line: %s (%s) - trying again in %d s; the live chart updates every 2 s meanwhile.",was?"closed":"could not connect",why,(int)(g_lwWait/1000));
  }
// One frame to the server: client frames are masked (RFC 6455). op 0x1 text, 0x8 close, 0xA pong.
bool LwFrame(int op,const uchar &pl[])
  {
   if(g_lw==INVALID_HANDLE) return false;
   int n=ArraySize(pl), h=(n<126) ? 2 : (n<65536 ? 4 : 10);
   uchar f[]; ArrayResize(f,h+4+n);
   f[0]=(uchar)(0x80|op);
   if(n<126) f[1]=(uchar)(0x80|n);
   else if(n<65536){ f[1]=(uchar)(0x80|126); f[2]=(uchar)((n>>8)&0xFF); f[3]=(uchar)(n&0xFF); }
   else { f[1]=(uchar)(0x80|127); for(int i=0;i<8;i++) f[2+i]=(uchar)((i<4) ? 0 : ((n>>(8*(7-i)))&0xFF)); }
   uchar m[4];
   for(int i=0;i<4;i++){ m[i]=(uchar)(MathRand()&0xFF); f[h+i]=m[i]; }
   for(int i=0;i<n;i++) f[h+4+i]=(uchar)(pl[i]^m[i%4]);
   ResetLastError();
   int sent=SocketTlsSend(g_lw,f,ArraySize(f));
   if(sent!=ArraySize(f)){ LwDrop("send "+IntegerToString(GetLastError())); return false; }
   return true;
  }
bool LwText(string s)
  {
   uchar b[]; int n=StringToCharArray(s,b,0,StringLen(s),CP_UTF8);
   if(n<0) return false;
   ArrayResize(b,n);
   return LwFrame(0x1,b);
  }
string LwBroadcast(string ev,string payload)
  {
   return "{\"topic\":\""+g_lwTopic+"\",\"event\":\"broadcast\",\"payload\":{\"type\":\"broadcast\",\"event\":\""+ev+"\",\"payload\":"+payload+"},\"ref\":\""+LwRef()+"\",\"join_ref\":\"1\"}";
  }
// Open the socket and ask for the WebSocket upgrade. The connect blocks up to 2.5 s, so it is tried at most every few
// seconds and backs off after failures.
void LwOpen()
  {
   g_lwTopic=LwTopic();
   if(StringLen(g_lwTopic)==0){ g_lwOff=true; return; }
   g_lwRelay=LwRelayWanted(); g_lwHost=g_lwRelay ? LW_RELAY : LW_HOST;
   ResetLastError();
   g_lw=SocketCreate();
   if(g_lw==INVALID_HANDLE){ LwDrop("socket "+IntegerToString(GetLastError())); return; }
   if(!SocketConnect(g_lw,g_lwHost,443,2500))
     {
      int e=GetLastError();
      SocketClose(g_lw); g_lw=INVALID_HANDLE;
      if(e==4014 && g_lwRelay)   // the relay's address is not in MT5's list yet: Supabase meanwhile, and say how
        {
         g_lwRelayNoAt=GetTickCount(); if(g_lwRelayNoAt==0) g_lwRelayNoAt=1; g_lwFailAt=0;
         Print("Live line: for prices at full speed, add https://"+LW_RELAY+" under Tools > Options > Expert Advisors > Allow WebRequest (then restart the EA). Using Supabase (every 2 s) until then.");
         return;
        }
      if(e==4014)   // ERR_FUNCTION_NOT_ALLOWED: the address is not in the allowed list
        {
         g_lwOff=true;
         Print("Live line: MT5 does not allow the connection. Add https://"+LW_HOST+" under Tools > Options > Expert Advisors > Allow WebRequest. The live chart updates every 2 s until then.");
         return;
        }
      LwDrop("connect "+IntegerToString(e)); return;
     }
   SocketTimeouts(g_lw,1500,1500);
   // port 443: the terminal normally sets up TLS itself; if not, do it here
   string subj, iss, ser, thumb; datetime expiry;
   if(!SocketTlsCertificate(g_lw,subj,iss,ser,thumb,expiry) && !SocketTlsHandshake(g_lw,g_lwHost)){ LwDrop("tls "+IntegerToString(GetLastError())); return; }
   uchar raw[16], none[], key[];
   for(int i=0;i<16;i++) raw[i]=(uchar)(MathRand()&0xFF);
   CryptEncode(CRYPT_BASE64,raw,none,key);
   string req="GET /realtime/v1/websocket?apikey="+SYNC_KEY+"&vsn=1.0.0 HTTP/1.1\r\nHost: "+g_lwHost+"\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
             +"Sec-WebSocket-Key: "+CharArrayToString(key,0,WHOLE_ARRAY,CP_UTF8)+"\r\nSec-WebSocket-Version: 13\r\n\r\n";
   uchar b[]; int n=StringToCharArray(req,b,0,StringLen(req),CP_UTF8);
   ResetLastError();
   if(SocketTlsSend(g_lw,b,n)!=n){ LwDrop("upgrade "+IntegerToString(GetLastError())); return; }
   g_lwState=1; g_lwAt=GetTickCount(); g_lwRx=g_lwAt; ArrayResize(g_lwIn,0);
  }
// A whole text message from the server (Phoenix, vsn 1.0.0: {"topic","event","payload","ref"})
// v9.00: what this chart is, for Live Charts: the EA's version, the chart's symbol as MT5 names it, its digits
// "hi": this chart's symbol and digits, and its account's login (Live Charts names the trade log after the account it is on)
// v9.06: MT5's Algo Trading button (and this EA's own "Allow Algo Trading") - off, no order can be placed, from here or from the app
bool AlgoOn(){ return TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)!=0 && MQLInfoInteger(MQL_TRADE_ALLOWED)!=0; }
int  g_lwAl=-1;                       // v9.06: Algo Trading as last told to the app
string LwHi(){ return StringFormat("{\"v\":\"9.28\",\"sym\":\"%s\",\"dg\":%d,\"lg\":%I64d,\"tm\":%d,\"rl\":%d,\"al\":%d,\"mb\":%d,\"vp\":%d,\"cl\":%d}",_Symbol,_Digits,AccountInfoInteger(ACCOUNT_LOGIN),AppTradeOn()?1:0,g_lwRelay?1:0,AlgoOn()?1:0,TerminalInfoInteger(TERMINAL_MAXBARS),g_onVps?1:0,g_inCloud?1:0); }   // al: Algo Trading on (9.06); vp: on the MT5 VPS (9.08)
// v9.06 (Nestor, 19 Oct 2026: "whatever messages appear in MT5 i need to also see them in the app"): every message this EA writes on its
// chart (Flash) goes to Session Terminal too, which shows it on Live Charts. Only while the line is up; nothing is queued.
void LwMsg(string m)
  {
   if(g_lwState!=3 || StringLen(m)==0) return;
   StringReplace(m,"\\","/"); StringReplace(m,"\"","'");
   LwText(LwBroadcast("emsg",StringFormat("{\"m\":\"%s\",\"sym\":\"%s\",\"lg\":\"%I64d\"}",m,_Symbol,AccountInfoInteger(ACCOUNT_LOGIN))));
  }   // rl: on the relay (every tick)   // tm: trade management from the app is on
// a number after a key in a message from the app (def when it is not there)
long LwNum(string s,string key,long def)
  {
   int p=StringFind(s,key); if(p<0) return def;
   p+=StringLen(key); string d=""; int n=StringLen(s);
   while(p<n){ ushort c=StringGetCharacter(s,p); if(c>='0' && c<='9') d+=ShortToString(c); else if(StringLen(d)>0 || c!=' ') break; p++; }
   return (StringLen(d)>0) ? StringToInteger(d) : def;
  }
// a text value after a key (the key ends with its opening quote)
string LwStr(string s,string key)
  {
   int p=StringFind(s,key); if(p<0) return "";
   p+=StringLen(key); int e=StringFind(s,"\"",p); if(e<0) return "";
   return StringSubstr(s,p,e-p);
  }
// how often the price goes out now: the fastest any window asked for in the last 45 s
uint LwInterval()
  {
   // v9.13 (Nestor, 23 Oct 2026: "if we are ever going to use this when the server fails the candles have to be just as fast
   // loading as the tick by tick"): Supabase, the way round when the relay is down, every tick too; the speeds the app asks for
   // (2 a second / every 2 s / every 5 s) are kept only for the day's brake, see LwBraked
   if(g_lwRelay || !LwBraked()) return LW_RELAY_MS;
   uint now=GetTickCount();
   if(g_lwFastAt!=0 && now-g_lwFastAt<LW_WATCH_MS) return LW_FAST_MS;
   if(g_lwMidAt!=0 && now-g_lwMidAt<LW_WATCH_MS) return LW_MID_MS;
   return LW_SLOW_MS;
  }
// v9.02: a candle in another symbol's digits (the watchlist hub streams symbols with no chart of their own)
string LwBarVD(const MqlRates &b,int dg)
  {
   long tu=(long)b.time-SrvOffAt(b.time);
   return IntegerToString(tu)+","+DoubleToString(b.open,dg)+","+DoubleToString(b.high,dg)+","+DoubleToString(b.low,dg)+","+DoubleToString(b.close,dg)+","+IntegerToString((long)b.tick_volume);
  }
// one 1-minute candle as "t,o,h,l,c,tick volume", t in UTC seconds (the broker offset of its own date)
string LwBarV(const MqlRates &b)
  {
   long tu=(long)b.time-SrvOffAt(b.time);
   return IntegerToString(tu)+","+DoubleToString(b.open,_Digits)+","+DoubleToString(b.high,_Digits)+","+DoubleToString(b.low,_Digits)+","+DoubleToString(b.close,_Digits)+","+IntegerToString((long)b.tick_volume);
  }
// v9.00 Live Charts: the chart's last closed 1-minute candles, oldest first (at most LW_HIST_MAX), when a window asks - the
// store keeps 1-minute candles only around trades, so the day's minutes come from MT5 itself, LW_HIST_PART to a message.
// v9.01 (Nestor, 18 Oct 2026: "yes do it for all these timeframes"): the ask can name another timeframe (tf, in minutes:
// 5, 15, 60, 240 or 1440 - the app builds 12h, 1W and 1Y from those) for a symbol with no stored candles of it, so Live
// Charts has long history on any symbol without storing it; up to LW_HIST_TF_MAX candles, LW_HIST_TF_PART to a message.
void BrokerDstDetect();   // the broker's summer-time rule, defined below
ENUM_TIMEFRAMES LwPer(int tf)
  {
   switch(tf)
     {
      case 1: return PERIOD_M1; case 5: return PERIOD_M5; case 15: return PERIOD_M15; case 60: return PERIOD_H1;
      case 240: return PERIOD_H4; case 720: return PERIOD_H12; case 1440: return PERIOD_D1;
     }
   return PERIOD_CURRENT;
  }
void LwHist(int n,int tf=1,string sym="")
  {
   if(StringLen(sym)==0) sym=_Symbol;
   int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   ENUM_TIMEFRAMES per=LwPer(tf);
   if(per==PERIOD_CURRENT) return;   // a timeframe the app does not ask for
   int most=(tf==1) ? LW_HIST_MAX : LW_HIST_TF_MAX, part=(tf==1) ? LW_HIST_PART : LW_HIST_TF_PART;
   if(n<1) n=1;
   if(n>most) n=most;
   if(tf>1 && g_bdst<0) BrokerDstDetect();   // old bars go out with the right UTC times (the broker's summer time)
   MqlRates r[]; ArraySetAsSeries(r,false);
   int got=CopyRates(sym,per,1,n,r);       // shift 1: the last closed candle; not a series, so r[0] is the oldest
   if(got<=0) return;                      // MT5 still loading that history: the app asks again
   int parts=(got+part-1)/part;
   for(int k=0;k<parts;k++)
     {
      string rows="";
      for(int i=k*part;i<got && i<(k+1)*part;i++){ if(StringLen(rows)>0) rows+=";"; rows+=LwBarVD(r[i],dg); }
      if(!LwText(LwBroadcast("bars",StringFormat("{\"s\":\"%s\",\"lg\":%I64d,\"tf\":%d,\"i\":%d,\"of\":%d,\"rows\":\"%s\"}",sym,AccountInfoInteger(ACCOUNT_LOGIN),tf,k,parts,rows)))) return;   // v9.03: + lg
      LwCount();
     }
  }
// v9.00 Live Charts: this chart's symbol - the price, the ask and MT5's forming 1-minute candle with the one before it -
// while a Live Charts window shows it, at the speed the app asked for, whenever any of it changed
void LwStreamPx()
  {
   uint now=GetTickCount();
   if(g_lwSymAt==0 || now-g_lwSymAt>=LW_WATCH_MS) return;
   if(g_lwPxMs!=0 && now-g_lwPxMs<LwInterval()) return;
   MqlRates r[]; ArraySetAsSeries(r,true);
   if(CopyRates(_Symbol,PERIOD_M1,0,2,r)<2) return;   // r[0] forming, r[1] the one before
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID), ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   if(bid<=0) return;
   string bar=LwBarV(r[0]), pb=LwBarV(r[1]);
   string key=DoubleToString(bid,_Digits)+"|"+DoubleToString(ask,_Digits)+"|"+bar;
   if(key==g_lwPxKey) return;
   string p=StringFormat("{\"s\":\"%s\",\"lg\":%I64d,\"b\":%s,\"a\":%s,\"t\":%I64d,\"dg\":%d,\"bar\":\"%s\",\"pb\":\"%s\"}",   // v9.03: + lg
                         _Symbol,AccountInfoInteger(ACCOUNT_LOGIN),DoubleToString(bid,_Digits),DoubleToString(ask,_Digits),(long)TimeGMT(),_Digits,bar,pb);
   if(!LwText(LwBroadcast("px",p))) return;
   g_lwPxMs=now; g_lwPxKey=key;
   LwCount();
  }
// ---- v9.02 the watchlist hub (Nestor, 18 Oct 2026: "one EA streams every symbol in your list ... ok do it") ----
// The app names ONE of the member's EA charts as its hub (by "symbol|login"). That EA: streams the price of every symbol in
// the member's watchlist once a second ("q": symbol, bid, ask, the day before's close, digits) while Live Charts shows; answers
// a search of its broker's symbols ("syms" -> "symlist"); and streams the price, forming candle and history of a symbol Live
// Charts shows that has no EA chart of its own ("hs" in "watch", "by" in "hist") - so no MT5 chart is needed per symbol.
#define LW_WL_MAX   40           // symbols in a watchlist
#define LW_HUB_MAX  8            // symbols with no chart of their own on screen at once
string g_wlSyms[]; int g_wlN=0; uint g_wlAt=0, g_wlQAt=0, g_wlQFull=0; string g_wlQKey="", g_wlQLast[];
string g_hubSyms[]; int g_hubN=0; uint g_hubAt=0; uint g_hubPxMs[]; string g_hubPxKey[];
string LwKey(){ return _Symbol+"|"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)); }
// a comma list of symbols this broker has (added to Market Watch so their prices flow); at most `most`
int LwSymList(string csv,string &out[],int most)
  {
   string parts[]; int n=StringSplit(csv,',',parts), k=0; ArrayResize(out,0);
   for(int i=0;i<n && k<most;i++)
     {
      string sy=parts[i]; StringTrimLeft(sy); StringTrimRight(sy); if(StringLen(sy)==0) continue;
      bool cus=false; if(!SymbolExist(sy,cus)) continue;
      SymbolSelect(sy,true);
      ArrayResize(out,k+1); out[k]=sy; k++;
     }
   return k;
  }
void LwWlSet(string csv){ g_wlN=LwSymList(csv,g_wlSyms,LW_WL_MAX); g_wlAt=GetTickCount(); g_wlQKey=""; g_wlQFull=0; }
void LwHubSet(string csv)
  {
   g_hubN=LwSymList(csv,g_hubSyms,LW_HUB_MAX); g_hubAt=GetTickCount();
   if(ArraySize(g_hubPxMs)!=g_hubN){ ArrayResize(g_hubPxMs,g_hubN); ArrayResize(g_hubPxKey,g_hubN); for(int i=0;i<g_hubN;i++){ g_hubPxMs[i]=0; g_hubPxKey[i]=""; } }
  }
// the watchlist's prices. v9.13 (Nestor, 23 Oct 2026: "every second or every tick??"): every tick, at most LW_RELAY_MS apart
// like the chart's own price, on the relay or Supabase - only the symbols whose price changed, and all of them every 10 s
// (was: all of them once a second on the relay, every 5 s on Supabase)
void LwStreamQuotes()
  {
   uint now=GetTickCount();
   if(g_wlN==0 || now-g_wlAt>=LW_WATCH_MS) return;
   if(g_wlQAt!=0 && now-g_wlQAt<LW_RELAY_MS) return;
   bool full=(g_wlQFull==0 || now-g_wlQFull>=10000);
   if(ArraySize(g_wlQLast)!=g_wlN){ ArrayResize(g_wlQLast,g_wlN); for(int k=0;k<g_wlN;k++) g_wlQLast[k]=""; full=true; }
   string rows="";
   for(int i=0;i<g_wlN;i++)
     {
      string sy=g_wlSyms[i]; int dg=(int)SymbolInfoInteger(sy,SYMBOL_DIGITS);
      double b=SymbolInfoDouble(sy,SYMBOL_BID), a=SymbolInfoDouble(sy,SYMBOL_ASK), pc=iClose(sy,PERIOD_D1,1);
      string r=sy+","+DoubleToString(b,dg)+","+DoubleToString(a,dg)+","+DoubleToString(pc,dg)+","+IntegerToString(dg);
      if(!full && r==g_wlQLast[i]) continue;
      if(StringLen(rows)>0) rows+=";";
      rows+=r;
     }
   if(StringLen(rows)==0) return;
   if(!LwText(LwBroadcast("q",StringFormat("{\"by\":\"%s\",\"r\":\"%s\"}",LwKey(),rows)))) return;
   for(int j=0;j<g_wlN;j++)
     {
      string sy=g_wlSyms[j]; int dg=(int)SymbolInfoInteger(sy,SYMBOL_DIGITS);
      g_wlQLast[j]=sy+","+DoubleToString(SymbolInfoDouble(sy,SYMBOL_BID),dg)+","+DoubleToString(SymbolInfoDouble(sy,SYMBOL_ASK),dg)+","+DoubleToString(iClose(sy,PERIOD_D1,1),dg)+","+IntegerToString(dg);
     }
   g_wlQAt=now; if(full) g_wlQFull=now;
   LwCount();
  }
// the broker's symbols containing what was typed: those starting with it first; at most 20. v9.12 (Nestor, 23 Oct 2026: "so its
// easier to find an asset that i might not know the exact name of it in MT5"): then those whose broker description has it
// ("Gold vs US Dollar", "NASDAQ 100 Index"), and every result's description goes too ("d", in the same order)
void LwSymSearch(string q)
  {
   string Q=q; StringToUpper(Q); if(StringLen(Q)==0 || StringLen(Q)>20) return;
   string hit="", des=""; int n=0, tot=SymbolsTotal(false);
   for(int pass=0;pass<3 && n<20;pass++)
      for(int i=0;i<tot && n<20;i++)
        {
         string nm=SymbolName(i,false), U=nm; StringToUpper(U);
         int at=StringFind(U,Q);
         string d=SymbolInfoString(nm,SYMBOL_DESCRIPTION), D=d; StringToUpper(D);
         if(pass==0 && at!=0) continue;
         if(pass==1 && at<=0) continue;
         if(pass==2 && (at>=0 || StringFind(D,Q)<0)) continue;
         if(StringLen(hit)>0){ hit+=","; des+="|"; }
         hit+=nm; StringReplace(d,"|","/"); StringReplace(d,",",";"); des+=JsonSafe(d); n++;
        }
   LwText(LwBroadcast("symlist",StringFormat("{\"by\":\"%s\",\"q\":\"%s\",\"r\":\"%s\",\"d\":\"%s\"}",LwKey(),q,hit,des)));
   LwCount();
  }
// a symbol with no chart of its own, on a Live Charts chart: its price and forming candle, as this chart's own
void LwStreamHub()
  {
   uint now=GetTickCount();
   if(g_hubN==0 || now-g_hubAt>=LW_WATCH_MS) return;
   for(int i=0;i<g_hubN;i++)
     {
      if(g_hubPxMs[i]!=0 && now-g_hubPxMs[i]<LwInterval()) continue;
      string sy=g_hubSyms[i]; int dg=(int)SymbolInfoInteger(sy,SYMBOL_DIGITS);
      MqlRates r[]; ArraySetAsSeries(r,true);
      if(CopyRates(sy,PERIOD_M1,0,2,r)<2) continue;
      double bid=SymbolInfoDouble(sy,SYMBOL_BID), ask=SymbolInfoDouble(sy,SYMBOL_ASK);
      if(bid<=0) continue;
      string bar=LwBarVD(r[0],dg), pb=LwBarVD(r[1],dg);
      string key=DoubleToString(bid,dg)+"|"+DoubleToString(ask,dg)+"|"+bar;
      if(key==g_hubPxKey[i]) continue;
      string p=StringFormat("{\"s\":\"%s\",\"lg\":%I64d,\"b\":%s,\"a\":%s,\"t\":%I64d,\"dg\":%d,\"bar\":\"%s\",\"pb\":\"%s\"}",   // v9.03: + lg
                            sy,AccountInfoInteger(ACCOUNT_LOGIN),DoubleToString(bid,dg),DoubleToString(ask,dg),(long)TimeGMT(),dg,bar,pb);
      if(!LwText(LwBroadcast("px",p))) return;
      g_hubPxMs[i]=now; g_hubPxKey[i]=key;
      LwCount();
     }
  }
// ---- v9.02 orders from Live Charts (Nestor, 18 Oct 2026: no confirm box - "if i am going to have to press place order everytime
// i trade the oportunity of entering in a good position will be gone"). The app's "open" says where the stop goes (cp) and the
// order kind ("m", or "l"/"s" and the entry price, in ci); this EA does exactly what its key and a click on the chart do: the
// execution lines at that stop, then PlaceTrade() - its risk sizing, Min / Max SL, daily limit, BE, trailing and partials. It
// answers "ack" with the fill (price, lots, ticket) or why it did not trade. Its panel's settings travel both ways ("set" out,
// "cfg" in), so the panel in Live Charts and the one in MT5 always match ("YES it should change it too").
string LwWhy();                                                  // defined below
void LwAck(string id,bool ok,string a,string tk,string why);    // defined below
string g_lwSetSig=""; uint g_lwSetChk=0, g_lwSetAt=0;           // the settings last sent to the app, and when
void LwAckOpen(string id,bool ok,string why,double px,double vol,ulong tk,int dir)
  {
   StringReplace(why,"\"","'"); StringReplace(why,"\\","/");
   string p=StringFormat("{\"cid\":\"%s\",\"ok\":%d,\"ca\":\"open\",\"ctk\":\"%I64u\",\"m\":\"%s\",\"px\":%s,\"vol\":%s,\"dir\":%d,\"sym\":\"%s\"}",
                         id,ok?1:0,tk,why,DoubleToString(px,_Digits),DoubleToString(vol,2),dir,_Symbol);
   if(LwText(LwBroadcast("ack",p))) LwCount();
   Print("Session Terminal: order from the app - ",(ok?"done":"not placed"),(why!=""?" ("+why+")":""));
  }
void LwStream();   // defined below
// v9.25: a market order from Live Charts answered from inside PlaceTrade once MT5 has it filled and its stop on the fill (an:1, with the
// position's SL and TP), then the new trade's figures on the live line straight after - before this chart's drawing. Anything else (a
// refusal, a pending order, a fill not seen yet, a stop still to be re-anchored) is answered after PlaceTrade, as before.
void LwAckEarly(int dir)
  {
   string id=g_lwOpenCid; if(id=="" || g_lwOpenAcked || g_orderKind!=OK_MARKET) return;
   uint rc=g_sendRc; if(!(rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_DONE_PARTIAL)) return;
   double px=g_sendPx, sl=0.0, tp=0.0; bool an=false;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0 || !PositionSelectByTicket(t) || PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(g_sendOrder>0 && (ulong)PositionGetInteger(POSITION_IDENTIFIER)!=g_sendOrder) continue;
      if(px<=0) px=PositionGetDouble(POSITION_PRICE_OPEN);
      sl=PositionGetDouble(POSITION_SL); tp=PositionGetDouble(POSITION_TP); an=!g_anchorPending;
      break;
     }
   if(px<=0 || !an) return;
   string p=StringFormat("{\"cid\":\"%s\",\"ok\":1,\"ca\":\"open\",\"ctk\":\"%I64u\",\"m\":\"\",\"px\":%s,\"vol\":%s,\"dir\":%d,\"sym\":\"%s\",\"sl\":%s,\"tp\":%s,\"an\":1}",
                         id,g_sendOrder,DoubleToString(px,_Digits),DoubleToString(g_sendVol,2),dir,_Symbol,DoubleToString(sl,_Digits),DoubleToString(tp,_Digits));
   if(LwText(LwBroadcast("ack",p))) LwCount();
   g_lwOpenAcked=true;
   Print("Session Terminal: order from the app - done (answered at the fill)");
   if(LwWatched()) LwStream();
  }
void LwOpenCmd(string id,string p,string ix)
  {
   if(!g_active){ LwAckOpen(id,false,"inactive",0,0,0,0); return; }
   if(g_copyRole==CR_FOLLOW){ LwAckOpen(id,false,"follow",0,0,0,0); return; }
   double slp=NormalizeDouble(StringToDouble(p),_Digits);
   string k=StringSubstr(ix,0,1); double ent=NormalizeDouble(StringToDouble(StringSubstr(ix,1)),_Digits);
   ENUM_ORDER_KIND kind=(k=="l")?OK_LIMIT:((k=="s")?OK_STOP:OK_MARKET);
   if(slp<=0 || (kind!=OK_MARKET && ent<=0)){ LwAckOpen(id,false,"price",0,0,0,0); return; }
   bool was=g_execMode;
   if(g_orderKind!=kind){ g_orderKind=kind; SaveState(); }
   if(!g_execMode){ g_execMode=true; ShowExecutionLines(); }          // what a press of the execution key draws
   else ShowExecutionLines();
   if(kind!=OK_MARKET) EnsureHLine(LN_ENTRY,ent,EntryLineColour(),STYLE_SOLID,true);
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK), bid=SymbolInfoDouble(_Symbol,SYMBOL_BID), mid=(ask+bid)/2.0;
   double anchor=(kind==OK_MARKET) ? mid : ent;
   int side=(slp<anchor) ? -1 : +1;                                   // the stop below: a buy
   double ref=(kind==OK_MARKET) ? (side>0?bid:ask) : anchor;
   double dist=MathAbs(slp-ref)/g_pip;
   if(dist<g_minSL) dist=g_minSL; if(dist>g_maxSL) dist=g_maxSL;      // as the line is held on the chart
   g_slSetPips=dist; g_slSetSide=side; RedrawTargets();
   g_sendTried=false; g_flashMsg=""; g_ruCode="";
   g_lwOpenCid=id; g_lwOpenAcked=false;                               // v9.25: PlaceTrade answers at the fill (LwAckEarly)
   PlaceTrade();                                                      // the click
   bool early=g_lwOpenAcked; g_lwOpenCid=""; g_lwOpenAcked=false;
   bool ok=false; string why=""; double px=0, vol=0; ulong tk=0;
   if(g_sendTried)
     {
      uint rc=g_sendRc;   // v9.17: the send's own result (the re-anchor's modify comes after it)
      ok=(rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_PLACED || rc==TRADE_RETCODE_DONE_PARTIAL);
      if(ok){ px=g_sendPx; if(px<=0) px=(kind==OK_MARKET)?((side<0)?ask:bid):ent; vol=g_sendVol; tk=g_sendOrder; }
      else why=LwWhy();
     }
   else { why=g_flashMsg; StringReplace(why,"CANNOT TRADE: ",""); if(why=="") why="not placed"; if(StringLen(g_ruCode)>0) why=g_ruCode; }   // v9.15: a rule's code, the app words it
   if(g_execMode && (!was || !ok)){ g_execMode=false; HideExecutionLines(); BuildPanel(); }   // as it was (a placed trade turns it off anyway)
   if(!early) LwAckOpen(id,ok,why,px,vol,tk,-side);                  // v9.25: answered at the fill already
  }
// the panel's settings from Live Charts: "k=v;k=v" (the same names travel out in "set")
void LwCfgCmd(string id,string p)
  {
   string kv[]; int n=StringSplit(p,';',kv);
   for(int i=0;i<n;i++)
     {
      int e=StringFind(kv[i],"="); if(e<=0) continue;
      string k=StringSubstr(kv[i],0,e), v=StringSubstr(kv[i],e+1); double d=StringToDouble(v);
      if(k=="on"){ bool want=(d!=0); if(want!=g_active && !(want && DayLimitReached())) MasterSet(want); }
      else if(k=="ord") g_orderKind=(v=="l")?OK_LIMIT:((v=="s")?OK_STOP:OK_MARKET);
      else if(k=="key"){ int c=(int)d; if(c>=48 && c<=90) g_execKey=c; }
      else if(k=="rm") g_riskMode=(v=="percent")?RISK_PERCENT:((v=="lots")?RISK_FIXED_LOT:RISK_AMOUNT);
      else if(k=="ra"){ if(d>0) g_riskAmount=d; }
      else if(k=="rp"){ if(d>0) g_riskPercent=d; }
      else if(k=="fl"){ if(d>0) g_fixedLot=d; }
      else if(k=="mn"){ if(d>0) g_minSL=d; }
      else if(k=="mx"){ if(d>0) g_maxSL=d; }
      else if(k=="tpo") g_tpOn[0]=(d!=0);
      else if(k=="tpm") g_tpMode=(v=="pips")?TP_BY_PIPS:TP_BY_RR;
      else if(k=="tpv"){ if(d>0) g_tpVal[0]=d; }
      else if(k=="beo"){ if(d>=0) g_beOffset=d; }
      else if(k=="bem") g_beOffMode=(v=="rr")?BEOFF_BY_RR:BEOFF_BY_PIPS;
      else if(k=="mtd"){ if(d>=0) g_maxTradesDay=(int)d; }
      else if(k=="tsu") g_tsUnit=(v=="pips")?BEOFF_BY_PIPS:BEOFF_BY_RR;
      else if(k=="ts")
        {
         string a[]; int m=(StringLen(v)>0)?StringSplit(v,'/',a):0; if(m>TS_MAX) m=TS_MAX;
         for(int j=0;j<m;j++) g_tsDest[j]=StringToDouble(a[j]);
         while(g_tsCount>m){ int gone=--g_tsCount; ObjectDelete(0,TsName(gone)); ObjectDelete(0,TsTxt(gone)); g_tsFired[gone]=false; g_tsTrig[gone]=0.0; SaveTrailState(); }
         if(g_tsCount<m) g_tsCount=m;                                 // their lines appear next tick, as Add T does
        }
      else if(k=="pc")
        {
         string a[]; int m=(StringLen(v)>0)?StringSplit(v,'/',a):0; if(m>PC_MAX) m=PC_MAX;
         for(int j=0;j<m;j++){ double q=StringToDouble(a[j]); if(q>0 && q<=100) g_pcPct[j]=q; }
         while(g_pcCount>m){ int gone=--g_pcCount; ObjectDelete(0,PcName(gone)); ObjectDelete(0,PcTxt(gone)); g_pcFired[gone]=false; g_pcTrig[gone]=0.0; g_pcFails[gone]=0; SavePcState(); }
         if(g_pcCount<m) g_pcCount=m;
        }
     }
   if(g_maxSL<g_minSL) g_maxSL=g_minSL;
   SaveState(); BuildPanel(); if(g_execMode) RedrawTargets(); ChartRedraw();
   g_lwSetSig="";                                                    // the app hears the settings now in force at once
   LwAck(id,true,"cfg","","");
  }
// v9.16: the money a price move of 1.0 makes on one lot of this chart's symbol, in the account's currency (the app's SL / TP line money:
// lots x distance x this); to 4 significant figures, so "set" is not resent for every wobble of the exchange rate
double ValuePerUnit(){ double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE), ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE); return (tv>0 && ts>0) ? tv/ts : 0.0; }
string Sig4(double v){ if(v<=0) return "0"; int d=3-(int)MathFloor(MathLog10(v)); if(d<0) d=0; if(d>8) d=8; return DoubleToString(v,d); }
// this chart's panel settings to the app ("set"): when they change (looked at once a second) and every minute while watched
string LwSetBody()
  {
   string ts="";
   for(int i=0;i<g_tsCount;i++) ts+=(i>0?"/":"")+DoubleToString(g_tsDest[i],2);
   string ek=ShortToString((ushort)g_execKey);
   return LiveSettingsBody()+StringFormat(",\"order_kind\":\"%s\",\"exec_key\":\"%s\",\"active\":%d,\"pip\":%s,\"ts_unit\":\"%s\",\"ts\":\"%s\",\"digits\":%d",
          (g_orderKind==OK_LIMIT)?"limit":((g_orderKind==OK_STOP)?"stop":"market"),ek,g_active?1:0,DoubleToString(g_pip,8),(g_tsUnit==BEOFF_BY_RR)?"rr":"pips",ts,_Digits)+RulesStateJson()   // v9.15
          +StringFormat(",\"vpu\":%s",Sig4(ValuePerUnit()));   // v9.16: a price move of 1.0 on one lot, in the account's money (the app's line money)
  }
void LwSetSend(bool force)
  {
   uint now=GetTickCount();
   if(!force && now-g_lwSetChk<1000) return;
   g_lwSetChk=now;
   string b=LwSetBody();
   if(!force && b==g_lwSetSig && !(LwWatched() && now-g_lwSetAt>=60000)) return;
   if(!LwText(LwBroadcast("set",StringFormat("{\"s\":\"%s\",\"lg\":%I64d,\"st\":{%s}}",_Symbol,AccountInfoInteger(ACCOUNT_LOGIN),b)))) return;
   g_lwSetSig=b; g_lwSetAt=now; LwCount();
  }
// ---- v9.02 MT5's Toolbox in Live Charts (Nestor, 18 Oct 2026: "yes like you would have in MT5 ... add the small history tab
// ... i would like to see the commissions like in MT5 history"). The app names one EA of the account ("acc" in "watch"): it streams
// the account - balance, equity, margin, free margin, margin level - with every open position and pending order ("acct", at most
// twice a second on the relay, every 2 s on Supabase, when anything changed and every 5 s anyway); asked ("dh"), it sends the
// positions closed in a period with their commission, swap and profit, and the deposits / withdrawals ("dhist", in parts).
uint g_acWant=0, g_acChk=0, g_acAt=0; string g_acKey="";
void LwStreamAcct()
  {
   uint now=GetTickCount();
   if(g_acWant==0 || now-g_acWant>=LW_WATCH_MS) return;
   uint every=g_lwRelay ? 500 : 2000; if(g_acChk!=0 && now-g_acChk<every) return; g_acChk=now;
   string pos="";
   for(int i=0;i<PositionsTotal();i++)
     {
      ulong tk=PositionGetTicket(i); if(tk==0 || !PositionSelectByTicket(tk)) continue;
      string sy=PositionGetString(POSITION_SYMBOL); int dg=(int)SymbolInfoInteger(sy,SYMBOL_DIGITS);
      datetime ot=(datetime)PositionGetInteger(POSITION_TIME);
      if(StringLen(pos)>0) pos+=";";
      pos+=StringFormat("%I64u,%s,%I64d,%s,%s,%s,%s,%s,%s,%s,%s,%d",tk,sy,(long)ot-SrvOffAt(ot),(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY)?"buy":"sell",
           DoubleToString(PositionGetDouble(POSITION_VOLUME),2),DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN),dg),DoubleToString(PositionGetDouble(POSITION_SL),dg),
           DoubleToString(ShownTP(tk,PositionGetDouble(POSITION_TP)),dg),DoubleToString(PositionGetDouble(POSITION_PRICE_CURRENT),dg),DoubleToString(PositionGetDouble(POSITION_PROFIT),2),
           DoubleToString(PositionGetDouble(POSITION_SWAP),2),dg);
     }
   string ord="";
   for(int i=0;i<OrdersTotal();i++)
     {
      ulong tk=OrderGetTicket(i); if(tk==0 || !OrderSelect(tk)) continue;
      string sy=OrderGetString(ORDER_SYMBOL); int dg=(int)SymbolInfoInteger(sy,SYMBOL_DIGITS);
      long ty=OrderGetInteger(ORDER_TYPE);
      string tn=(ty==ORDER_TYPE_BUY_LIMIT)?"buy limit":((ty==ORDER_TYPE_SELL_LIMIT)?"sell limit":((ty==ORDER_TYPE_BUY_STOP)?"buy stop":((ty==ORDER_TYPE_SELL_STOP)?"sell stop":"order")));
      double cur=(ty==ORDER_TYPE_BUY_LIMIT || ty==ORDER_TYPE_BUY_STOP) ? SymbolInfoDouble(sy,SYMBOL_ASK) : SymbolInfoDouble(sy,SYMBOL_BID);
      datetime st=(datetime)OrderGetInteger(ORDER_TIME_SETUP);
      if(StringLen(ord)>0) ord+=";";
      ord+=StringFormat("%I64u,%s,%I64d,%s,%s,%s,%s,%s,%s,%d",tk,sy,(long)st-SrvOffAt(st),tn,DoubleToString(OrderGetDouble(ORDER_VOLUME_CURRENT),2),
           DoubleToString(OrderGetDouble(ORDER_PRICE_OPEN),dg),DoubleToString(OrderGetDouble(ORDER_SL),dg),DoubleToString(OrderGetDouble(ORDER_TP),dg),DoubleToString(cur,dg),dg);
     }
   string a=StringFormat("\"by\":\"%s\",\"lg\":%I64d,\"cur\":\"%s\",\"bal\":%s,\"eq\":%s,\"mg\":%s,\"fm\":%s,\"ml\":%s,\"pos\":\"%s\",\"ord\":\"%s\"",
          LwKey(),AccountInfoInteger(ACCOUNT_LOGIN),AccountInfoString(ACCOUNT_CURRENCY),DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),
          DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY),2),DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN),2),DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE),2),
          DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_LEVEL),2),pos,ord);
   if(a==g_acKey && now-g_acAt<5000) return;
   if(!LwText(LwBroadcast("acct","{"+a+"}"))) return;
   g_acKey=a; g_acAt=now; LwCount();
  }
void LwDealHist(string rid,long from,long to)
  {
   long off=BrokerOff(); datetime f=(datetime)(from+off), t=(datetime)(to+off);
   double dep=0, wd=0, cr=0; ulong pids[]; int np=0;
   if(HistorySelect(f,t))
     {
      int n=HistoryDealsTotal();
      for(int i=0;i<n;i++)
        {
         ulong d=HistoryDealGetTicket(i); if(d==0) continue;
         long ty=HistoryDealGetInteger(d,DEAL_TYPE);
         if(ty==DEAL_TYPE_BALANCE){ double p=HistoryDealGetDouble(d,DEAL_PROFIT); if(p>=0) dep+=p; else wd+=p; continue; }
         if(ty==DEAL_TYPE_CREDIT){ cr+=HistoryDealGetDouble(d,DEAL_PROFIT); continue; }
         if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL) continue;
         long en=HistoryDealGetInteger(d,DEAL_ENTRY); if(en!=DEAL_ENTRY_OUT && en!=DEAL_ENTRY_INOUT && en!=DEAL_ENTRY_OUT_BY) continue;
         ArrayResize(pids,np+1,1024); pids[np]=(ulong)HistoryDealGetInteger(d,DEAL_POSITION_ID); np++;
        }
     }
   if(np>1) ArraySort(pids);   // all history, no limit (Nestor, 18 Oct 2026: "can this not have a limit?"): sorted, each position once
   string rows[]; int nr=0;
   for(int k=0;k<np;k++)
     {
      if(k>0 && pids[k]==pids[k-1]) continue;   // a position closed in parts has several closing deals
      if(!HistorySelectByPosition(pids[k])) continue;
      int m=HistoryDealsTotal(); string sy=""; int dir=0; double inV=0,inPV=0,outV=0,outPV=0,com=0,swp=0,pr=0,sl=0,tp=0; datetime ot=0,ct=0;
      for(int j=0;j<m;j++)
        {
         ulong d=HistoryDealGetTicket(j); if(d==0) continue;
         long ty=HistoryDealGetInteger(d,DEAL_TYPE); if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL) continue;
         long en=HistoryDealGetInteger(d,DEAL_ENTRY); double v=HistoryDealGetDouble(d,DEAL_VOLUME), px=HistoryDealGetDouble(d,DEAL_PRICE); datetime tt=(datetime)HistoryDealGetInteger(d,DEAL_TIME);
         if(sy=="") sy=HistoryDealGetString(d,DEAL_SYMBOL);
         com+=HistoryDealGetDouble(d,DEAL_COMMISSION); swp+=HistoryDealGetDouble(d,DEAL_SWAP); pr+=HistoryDealGetDouble(d,DEAL_PROFIT);
         if(en==DEAL_ENTRY_IN){ inV+=v; inPV+=px*v; if(ot==0 || tt<ot){ ot=tt; dir=(ty==DEAL_TYPE_BUY)?1:-1; } if(sl==0) sl=HistoryDealGetDouble(d,DEAL_SL); if(tp==0) tp=HistoryDealGetDouble(d,DEAL_TP); }
         else { outV+=v; outPV+=px*v; if(tt>ct) ct=tt; double s2=HistoryDealGetDouble(d,DEAL_SL), t2=HistoryDealGetDouble(d,DEAL_TP); if(s2>0) sl=s2; if(t2>0) tp=t2; }
        }
      if(outV<=0 || inV<=0 || ct<f) continue;
      int dg=(int)SymbolInfoInteger(sy,SYMBOL_DIGITS); if(dg<=0) dg=5;
      ArrayResize(rows,nr+1,1024);
      rows[nr]=StringFormat("%I64u,%s,%I64d,%s,%s,%s,%s,%s,%I64d,%s,%s,%s,%s,%d",pids[k],sy,(long)ot-SrvOffAt(ot),(dir>0)?"buy":"sell",DoubleToString(inV,2),
               DoubleToString(inPV/inV,dg),DoubleToString(sl,dg),DoubleToString(tp,dg),(long)ct-SrvOffAt(ct),DoubleToString(outPV/outV,dg),DoubleToString(com,2),
               DoubleToString(swp,2),DoubleToString(pr,2),dg);
      nr++;
     }
   int part=150, parts=(nr+part-1)/part; if(parts<1) parts=1;
   for(int p=0;p<parts;p++)
     {
      string body="";
      for(int i=p*part;i<nr && i<(p+1)*part;i++){ if(StringLen(body)>0) body+=";"; body+=rows[i]; }
      if(!LwText(LwBroadcast("dhist",StringFormat("{\"by\":\"%s\",\"rid\":\"%s\",\"i\":%d,\"of\":%d,\"dep\":%s,\"wd\":%s,\"cr\":%s,\"bal\":%s,\"rows\":\"%s\"}",
                LwKey(),rid,p,parts,DoubleToString(dep,2),DoubleToString(wd,2),DoubleToString(cr,2),DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),body)))) return;
      LwCount();
     }
  }
// ---- Trade management from Session Terminal (18 Oct 2026, Nestor: "start the trade management from the app now") ----
// The app sends "cmd" on the live line to move this trade's SL, TP, BE trigger or a T / P step, or to close it (Move to BE and
// Close 50% were left to the EA's own BE and partial closes - Nestor, 18 Oct 2026). This EA acts only when the member switched it on (InpAppTrade), on its own account and
// its own trade on this chart's symbol, for a command made in the last 2 minutes, seen once, and signed with the sync token
// (HMAC-SHA256) - knowing the channel's name is not enough. It does what the same drag or key does on this chart, then
// answers "ack" with how it went (the broker's words when it refuses).
#define LW_CMD_AGE 120   // seconds a command stays good (the PC's clock and the app's may differ a little)
string g_lwCmdIds[];
string LwHex(const uchar &a[],int n){ string s=""; for(int i=0;i<n;i++) s+=StringFormat("%02x",a[i]); return s; }
string LwHmac(string key,string msg)
  {
   uchar k[],m[],kb[],ip[],op[],h1[],h2[],nk[];
   int kn=StringToCharArray(key,k,0,WHOLE_ARRAY,CP_UTF8)-1; if(kn<0) kn=0; ArrayResize(k,kn);   // without the closing zero
   if(kn>64){ uchar t[]; CryptEncode(CRYPT_HASH_SHA256,k,nk,t); ArrayResize(k,0); ArrayCopy(k,t); kn=ArraySize(k); }
   ArrayResize(kb,64); ArrayInitialize(kb,0); if(kn>0) ArrayCopy(kb,k,0,0,kn);
   int mn=StringToCharArray(msg,m,0,WHOLE_ARRAY,CP_UTF8)-1; if(mn<0) mn=0;
   ArrayResize(ip,64+mn); for(int i=0;i<64;i++) ip[i]=(uchar)(kb[i]^0x36); if(mn>0) ArrayCopy(ip,m,64,0,mn);
   if(CryptEncode(CRYPT_HASH_SHA256,ip,nk,h1)!=32) return "";
   ArrayResize(op,96); for(int i=0;i<64;i++) op[i]=(uchar)(kb[i]^0x5c); ArrayCopy(op,h1,64,0,32);
   if(CryptEncode(CRYPT_HASH_SHA256,op,nk,h2)!=32) return "";
   return LwHex(h2,32);
  }
bool LwPos(ulong tk)
  {
   if(!PositionSelectByTicket(tk)) return false;
   if(PositionGetString(POSITION_SYMBOL)!=_Symbol) return false;
   return PositionGetInteger(POSITION_MAGIC)==InpMagic;
  }
string LwWhy(){ return IntegerToString((int)trade.ResultRetcode())+" "+trade.ResultRetcodeDescription(); }
void LwMoveLine(string name,double price,string txt,string label,color clr)
  {
   if(ObjectFind(0,name)>=0) ObjectSetDouble(0,name,OBJPROP_PRICE,price);
   if(txt!="" && ObjectFind(0,name)>=0) SetLineText(txt,price,label,clr);
  }
// the answer: done or not (and why), with the trade's stop and target as the broker holds them now
void LwAck(string id,bool ok,string a,string tk,string why)
  {
   StringReplace(why,"\"","'"); StringReplace(why,"\\","/");
   ulong t=(ulong)StringToInteger(tk); bool open=PositionSelectByTicket(t);
   double sl=open?PositionGetDouble(POSITION_SL):0.0, tp=open?ShownTP(t,PositionGetDouble(POSITION_TP)):0.0;   // v9.16: the aim
   string p=StringFormat("{\"cid\":\"%s\",\"ok\":%d,\"ca\":\"%s\",\"ctk\":\"%s\",\"m\":\"%s\",\"sl\":%s,\"tp\":%s,\"open\":%d}",
                         id,ok?1:0,a,tk,why,DoubleToString(sl,_Digits),DoubleToString(tp,_Digits),open?1:0);
   if(LwText(LwBroadcast("ack",p))) LwCount();
   Print("Session Terminal: ",a," on #",tk," - ",(ok?"done":"refused"),(why!=""?" ("+why+")":""));
  }
// v9.14 (Nestor, 24 Oct 2026: "make it seamless ... try to make it faster than 2 to 3 seconds"): a symbol shown in Live Charts that
// this cloud MT5 has no chart for. This EA opens it here and puts the EA on it from the template the cloud agent writes
// (STCloudEA.tpl: the account's sync token, App trading and settings), so that symbol's own EA feeds Live Charts and takes its
// orders in about a second - before 9.14 the server restarted the whole MT5 (20-40 s, every chart paused). Only on Session
// Terminal's server, only signed and fresh. The symbols with a chart go to MQL5\Files\stcloud_charts.txt, so the agent knows it
// needn't restart for them.
#define CHART_TPL "STCloudEA.tpl"
void LwChartsFile(string drop="",long keep=-1)   // v9.15: drop - the symbol whose charts were just closed (ChartClose takes a moment), keep - the one left
  {
   string all="";
   for(long c=ChartFirst();c>=0;c=ChartNext(c)){ string cs=ChartSymbol(c); if(cs==drop && c!=keep) continue; if(StringFind(","+all+",",","+cs+",")<0) all+=(StringLen(all)>0?",":"")+cs; }
   int f=FileOpen("stcloud_charts.txt",FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(f==INVALID_HANDLE) return;
   FileWriteString(f,all+"\n"+IntegerToString((long)TimeGMT())+"\n");
   FileClose(f);
  }
void LwChartCmd(string id,string sym)
  {
   bool cus=false;
   if(!g_inCloud){ LwAck(id,false,"chart","","notcloud"); return; }
   if(StringLen(sym)==0 || !SymbolExist(sym,cus)){ LwAck(id,false,"chart","","nosym"); return; }
   long have=-1;
   for(long c=ChartFirst();c>=0;c=ChartNext(c)) if(ChartSymbol(c)==sym){ have=c; if(ChartGetString(c,CHART_EXPERT_NAME)!="") break; }
   if(have>=0 && ChartGetString(have,CHART_EXPERT_NAME)!=""){ LwChartsFile(); LwAck(id,true,"chart","",sym); return; }   // there already
   SymbolSelect(sym,true);
   long cid=(have>=0)?have:ChartOpen(sym,PERIOD_M15);
   if(cid<=0){ LwAck(id,false,"chart","","open "+IntegerToString(GetLastError())); return; }
   ResetLastError();
   bool ok=ChartApplyTemplate(cid,"\\Profiles\\Templates\\"+CHART_TPL);   // MQL5\Profiles\Templates
   if(!ok){ ResetLastError(); ok=ChartApplyTemplate(cid,CHART_TPL); }          // ...or the terminal's own Profiles\Templates
   if(!ok){ int e=GetLastError(); if(have<0) ChartClose(cid); LwAck(id,false,"chart","","tpl "+IntegerToString(e)); return; }
   LwChartsFile();
   Print("Session Terminal: opened ",sym," with the EA for Live Charts");
   LwAck(id,true,"chart","",sym);
  }
// v9.15 (24 Oct 2026, Nestor approved keeping the watchlist's charts open on the cloud MT5): "unchart" closes every chart of a symbol
// the watchlist dropped - never the chart the command came to (the hub's own), and never while this account has a trade or an
// order waiting on that symbol (its chart's EA manages it). Signed and fresh like "chart".
void LwUnchartCmd(string id,string sym)
  {
   if(!g_inCloud){ LwAck(id,false,"unchart","","notcloud"); return; }
   if(StringLen(sym)==0){ LwAck(id,false,"unchart","","nosym"); return; }
   for(int i=PositionsTotal()-1;i>=0;i--){ ulong t=PositionGetTicket(i); if(t>0 && PositionSelectByTicket(t) && PositionGetString(POSITION_SYMBOL)==sym){ LwAck(id,false,"unchart","","open"); return; } }
   for(int i=OrdersTotal()-1;i>=0;i--){ ulong t=OrderGetTicket(i); if(t>0 && OrderSelect(t) && OrderGetString(ORDER_SYMBOL)==sym){ LwAck(id,false,"unchart","","order"); return; } }
   long me=ChartID(), cl[]; int n=0;
   for(long c=ChartFirst();c>=0;c=ChartNext(c)) if(ChartSymbol(c)==sym && c!=me){ int k=ArraySize(cl); ArrayResize(cl,k+1); cl[k]=c; }
   for(int i=0;i<ArraySize(cl);i++) if(ChartClose(cl[i])) n++;
   LwChartsFile(sym,me);
   Print("Session Terminal: closed ",n," ",sym," chart(s) for Live Charts");
   LwAck(id,true,"unchart","",sym+":"+IntegerToString(n));
  }
void LwCmd(string s)
  {
   string id=LwStr(s,"\"cid\":\""), lg=LwStr(s,"\"clg\":\""), sy=LwStr(s,"\"csy\":\""), tk=LwStr(s,"\"ctk\":\""), a=LwStr(s,"\"ca\":\"");
   string p=LwStr(s,"\"cp\":\""), ix=LwStr(s,"\"ci\":\""), ts=LwStr(s,"\"cts\":\""), h=LwStr(s,"\"ch\":\"");
   if(id=="" || sy!=_Symbol || lg!=IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))) return;   // another chart's or account's: its EA answers
   for(int i=0;i<ArraySize(g_lwCmdIds);i++) if(g_lwCmdIds[i]==id) return;                        // seen already: done once only
   int n=ArraySize(g_lwCmdIds); if(n>=64){ ArrayRemove(g_lwCmdIds,0,1); n--; } ArrayResize(g_lwCmdIds,n+1); g_lwCmdIds[n]=id;
   string msg="v1|"+id+"|"+lg+"|"+sy+"|"+tk+"|"+a+"|"+p+"|"+ix+"|"+ts;
   if(a=="chart")   // v9.14: open a symbol's chart with the EA - not a trade, so App trading needn't be on; signed and fresh all the same
     {
      if(StringLen(g_syncTokenEff)==0 || LwHmac(g_syncTokenEff,msg)!=h){ LwAck(id,false,a,tk,"sig"); return; }
      long age0=(long)TimeGMT()-StringToInteger(ts);
      if(age0>LW_CMD_AGE || age0<-LW_CMD_AGE){ LwAck(id,false,a,tk,"old"); return; }
      LwChartCmd(id,p); return;
     }
   if(a=="unchart")   // v9.15: close a symbol's charts the watchlist dropped - not a trade either; signed and fresh
     {
      if(StringLen(g_syncTokenEff)==0 || LwHmac(g_syncTokenEff,msg)!=h){ LwAck(id,false,a,tk,"sig"); return; }
      long age2=(long)TimeGMT()-StringToInteger(ts);
      if(age2>LW_CMD_AGE || age2<-LW_CMD_AGE){ LwAck(id,false,a,tk,"old"); return; }
      LwUnchartCmd(id,p); return;
     }
   if(a=="rules")   // v9.15: this account's order rules from Session Terminal - saved for every chart of the account
     {
      if(StringLen(g_syncTokenEff)==0 || LwHmac(g_syncTokenEff,msg)!=h){ LwAck(id,false,a,tk,"sig"); return; }
      long age1=(long)TimeGMT()-StringToInteger(ts);
      if(age1>LW_CMD_AGE || age1<-LW_CMD_AGE){ LwAck(id,false,a,tk,"old"); return; }
      RulesSave(p); RulesParse(p); RulesEval(true); g_lwSetSig="";
      Print("Session Terminal: order rules ",(StringLen(p)>0 ? p : "none"));
      LwAck(id,true,a,tk,""); return;
     }
   if(!AppTradeOn()){ LwAck(id,false,a,tk,"off"); return; }   // v9.02: the panel's App trading button
   if(StringLen(g_syncTokenEff)==0 || LwHmac(g_syncTokenEff,msg)!=h){ LwAck(id,false,a,tk,"sig"); return; }
   long age=(long)TimeGMT()-StringToInteger(ts);
   if(age>LW_CMD_AGE || age<-LW_CMD_AGE){ LwAck(id,false,a,tk,"old"); return; }
   if(a=="open"){ LwOpenCmd(id,p,ix); return; }   // v9.02: a new order from Live Charts
   if(a=="cfg"){ LwCfgCmd(id,p); return; }        // v9.02: the panel's settings changed in Live Charts
   ulong t=(ulong)StringToInteger(tk);
   if(!LwPos(t)){ LwAck(id,false,a,tk,"gone"); return; }
   double px=NormalizeDouble(StringToDouble(p),_Digits);
   int k=(int)StringToInteger(ix);
   double sl=PositionGetDouble(POSITION_SL), tp=PositionGetDouble(POSITION_TP);
   bool ok=false; string why="";
   if(a=="sl")         // the live trade's SL line dragged (ModifyPositionsSL's move, on this ticket)
     {
      ok=trade.PositionModify(t,px,tp); if(!ok) why=LwWhy();
      int cnt; double now=PositionsSL(cnt); if(now>0) LwMoveLine(LN_MSL,now,TX_SL,"SL",COL_LINE_SL);
     }
   else if(a=="tp")    // the TP line dragged
     {
      // v9.17: MT5's TP exactly where it was let go, and aimed there
      ok=trade.PositionModify(t,sl,NormalizeDouble(px,_Digits)); if(!ok) why=LwWhy(); else { GlobalVariableSet(AimKey(t),px); AimSetB(t,NormalizeDouble(px,_Digits)); LwMoveLine(LN_TP+"0",px,TX_TP,"TP",COL_LINE_TP); }
     }
   else if(a=="be")    // the BE trigger line dragged
     {
      if(!g_beArmed) why="nobe";
      else { g_beTrigger=px; LwMoveLine(LN_BE,px,TX_BE,"BE",COL_LINE_BE); ok=true; }
     }
   else if(a=="ts")    // a trailing step dragged
     {
      if(k<0 || k>=g_tsCount || g_tsFired[k]) why="nostep";
      else { g_tsTrig[k]=px; LwMoveLine(TsName(k),px,TsTxt(k),TsLbl(k),COL_LINE_TS); SaveTrailState(); ok=true; }
     }
   else if(a=="pc")    // a partial-close step dragged
     {
      if(k<0 || k>=g_pcCount || g_pcFired[k]) why="nostep";
      else { g_pcTrig[k]=px; LwMoveLine(PcName(k),px,PcTxt(k),PcLineLbl(k),COL_LINE_PC); SavePcState(); ok=true; }
     }
   else if(a=="close") // all of it
     {
      ok=trade.PositionClose(t); if(!ok) why=LwWhy();
      if(ok){ int cnt; PositionsSL(cnt); if(cnt==0) g_beArmed=false; }
     }
   else if(a=="part")  // v9.15 (25 Oct 2026, the app's "Close 50%", any 1-99% since the same day): a share of it now, at market - cp the percent (50 when not given).
     {                 // The volume step and minimum lot hold; the partial-close ladder's steps stay as they were (they count from the
                       // original volume, as before); a Follow account mirrors it by its own copier rule, as any partial close
      double pct=StringToDouble(p); if(!(pct>0 && pct<100)) pct=50;
      string ps=PositionGetString(POSITION_SYMBOL);
      double vol=PositionGetDouble(POSITION_VOLUME), step=SymbolInfoDouble(ps,SYMBOL_VOLUME_STEP), vmin=SymbolInfoDouble(ps,SYMBOL_VOLUME_MIN);
      if(step<=0) step=0.01;
      double cut=NormalizeDouble(MathFloor(vol*pct/100.0/step+1e-9)*step,VolumeDigits(step));
      if(cut<vmin-1e-9 || vol-cut<vmin-1e-9) why="min";
      else { ok=trade.PositionClosePartial(t,cut); if(!ok) why=LwWhy(); }
      double left=NormalizeDouble(ok ? vol-cut : vol,VolumeDigits(step));   // what stays open (MT5 updates the position a moment later)
      StringReplace(why,"\"","'");
      string pj=StringFormat("{\"cid\":\"%s\",\"ok\":%d,\"ca\":\"part\",\"ctk\":\"%s\",\"m\":\"%s\",\"vol\":%s,\"left\":%s,\"open\":%d,\"mn\":%s}",
                             id,ok?1:0,tk,why,DoubleToString(ok?cut:0.0,2),DoubleToString(left,2),left>0?1:0,DoubleToString(vmin,2));   // mn: the broker's minimum lot, for "Too small to split"
      if(LwText(LwBroadcast("ack",pj))) LwCount();
      Print("Session Terminal: part (",DoubleToString(pct,0),"%) on #",tk," - ",(ok?"closed "+DoubleToString(cut,2)+" lots, "+DoubleToString(left,2)+" left":"refused ("+why+")"));
      ChartRedraw();
      return;
     }
   else why="unknown";
   ChartRedraw();
   LwAck(id,ok,a,tk,why);
  }
void LwOnText(string s)
  {
   if(g_lwState==2 && StringFind(s,"\"phx_reply\"")>=0 && StringFind(s,"\"ref\":\"1\"")>=0)
     {
      if(StringFind(s,"\"status\":\"ok\"")<0){ LwDrop("join refused"); g_lwWait=300000; return; }
      g_lwState=3; g_lwFails=0; if(g_lwRelay) g_lwRelayFails=0;
      if(g_lwRelay) Print("Live line: connected to Session Terminal's relay - live charts get every tick (up to 10 a second) while a window shows them.");
      else Print("Live line: connected - Session Terminal's live charts update while a window shows them (2 a second in your session, every 2 s with a trade open, every 5 s otherwise).");
      LwText(LwBroadcast("hi",LwHi()));   // a window already watching says so at once; Live Charts learns this chart's symbol
      LwSetSend(true);                     // v9.02: and its panel's settings
      return;
     }
   if(StringFind(s,"\"phx_error\"")>=0 || StringFind(s,"\"phx_close\"")>=0){ LwDrop("channel closed"); return; }
   if(StringFind(s,"\"event\":\"watch\"")>=0)
     {
      uint now=GetTickCount(); g_lwWatchAt=now;
      long ms=LwNum(s,"\"ms\":",LW_MID_MS);
      if(ms<=LW_FAST_MS) g_lwFastAt=now; else if(ms<=LW_MID_MS) g_lwMidAt=now;
      string ws=","+LwStr(s,"\"sym\":\"")+",";   // the symbols on screen, comma-separated: each Live Charts chart can have its own
      long wlg=LwNum(s,"\"lg\":",0);                 // v9.03: the account Live Charts shows (0: any)
      if(StringFind(ws,","+_Symbol+",")>=0) g_lwSymAt=(wlg==0 || wlg==AccountInfoInteger(ACCOUNT_LOGIN)) ? now : 0;
      if(LwStr(s,"\"hub\":\"")==LwKey()) LwHubSet(LwStr(s,"\"hs\":\""));   // v9.02: symbols on screen with no chart of their own
      if(LwStr(s,"\"acc\":\"")==LwKey()) g_acWant=now;                          // v9.02: this EA streams the account for the app's Trade tab
     }
   else if(StringFind(s,"\"event\":\"wl\"")>=0){ if(LwStr(s,"\"by\":\"")==LwKey()) LwWlSet(LwStr(s,"\"syms\":\"")); }       // v9.02: the watchlist
   else if(StringFind(s,"\"event\":\"syms\"")>=0){ if(LwStr(s,"\"by\":\"")==LwKey()) LwSymSearch(LwStr(s,"\"q\":\"")); }   // v9.02: a symbol search
   else if(StringFind(s,"\"event\":\"dh\"")>=0){ if(LwStr(s,"\"by\":\"")==LwKey()) LwDealHist(LwStr(s,"\"rid\":\""),LwNum(s,"\"from\":",0),LwNum(s,"\"to\":",0)); }   // v9.02: the History tab
   else if(StringFind(s,"\"event\":\"unwatch\"")>=0){ g_lwWatchAt=0; g_lwFastAt=0; g_lwMidAt=0; g_lwSymAt=0; g_hubAt=0; g_wlAt=0; g_acWant=0; }   // another window still watching says so again
   else if(StringFind(s,"\"event\":\"who\"")>=0){ LwText(LwBroadcast("hi",LwHi())); LwSetSend(true); }   // a window that joined after this chart (v9.02: + the settings)
   else if(StringFind(s,"\"event\":\"cmd\"")>=0) LwCmd(s);   // trade management from the app
   else if(StringFind(s,"\"event\":\"role\"")>=0){ if(LwNum(s,"\"lg\":",0)==AccountInfoInteger(ACCOUNT_LOGIN)) GlobalVariableSet(VpsKey("chk"),0.0); }   // v9.10: the copier role set in the app - asked at once (AsideTick)
   else if(StringFind(s,"\"event\":\"hist\"")>=0)   // v9.01: + tf; v9.02: + another symbol, asked of the hub ("by")
     {
      string hs=LwStr(s,"\"sym\":\"");
      long hlg=LwNum(s,"\"lg\":",0);                 // v9.03: asked of one account's EA (0: any)
      if(hs==_Symbol && (hlg==0 || hlg==AccountInfoInteger(ACCOUNT_LOGIN))) LwHist((int)LwNum(s,"\"n\":",600),(int)LwNum(s,"\"tf\":",1));
      else if(StringLen(hs)>0 && LwStr(s,"\"by\":\"")==LwKey()){ bool cus=false; if(SymbolExist(hs,cus)){ SymbolSelect(hs,true); LwHist((int)LwNum(s,"\"n\":",600),(int)LwNum(s,"\"tf\":",1),hs); } }
     }
  }
// Read what has arrived (never waits) and handle every whole frame in it.
void LwPump()
  {
   uchar blk[];
   for(int guard=0;guard<32 && g_lw!=INVALID_HANDLE;guard++)
     {
      ResetLastError();
      int len=SocketTlsReadAvailable(g_lw,blk,8192);
      if(len<0){ LwDrop("read "+IntegerToString(GetLastError())); return; }
      if(len==0){ if(!SocketIsConnected(g_lw)) LwDrop("connection lost"); break; }
      int n0=ArraySize(g_lwIn); ArrayResize(g_lwIn,n0+len); ArrayCopy(g_lwIn,blk,n0,0,len);
      g_lwRx=GetTickCount();
     }
   if(g_lw==INVALID_HANDLE) return;
   if(g_lwState==1)   // waiting for "HTTP/1.1 101 Switching Protocols" and the blank line after the headers
     {
      int n=ArraySize(g_lwIn), end=-1;
      for(int i=3;i<n;i++) if(g_lwIn[i-3]==13 && g_lwIn[i-2]==10 && g_lwIn[i-1]==13 && g_lwIn[i]==10){ end=i+1; break; }
      if(end<0) return;
      string head=CharArrayToString(g_lwIn,0,end,CP_UTF8);
      ArrayRemove(g_lwIn,0,end);
      if(StringFind(head," 101")<0){ LwDrop("upgrade refused"); return; }
      g_lwState=2; g_lwAt=GetTickCount(); g_lwHb=g_lwAt;
      LwText("{\"topic\":\""+g_lwTopic+"\",\"event\":\"phx_join\",\"payload\":{\"config\":{\"broadcast\":{\"ack\":false,\"self\":false},\"presence\":{\"enabled\":false},\"postgres_changes\":[],\"private\":false}},\"ref\":\"1\",\"join_ref\":\"1\"}");
      if(g_lw==INVALID_HANDLE) return;
     }
   while(g_lw!=INVALID_HANDLE)
     {
      int n=ArraySize(g_lwIn); if(n<2) break;
      int op=g_lwIn[0]&0x0F;
      bool masked=((g_lwIn[1]&0x80)!=0);
      long len=g_lwIn[1]&0x7F; int pos=2;
      if(len==126){ if(n<4) break; len=((long)g_lwIn[2]<<8)|(long)g_lwIn[3]; pos=4; }
      else if(len==127){ if(n<10) break; len=0; for(int i=2;i<10;i++) len=(len<<8)|(long)g_lwIn[i]; pos=10; }
      if(len>2000000){ LwDrop("frame too big"); return; }
      int mk=pos; if(masked) pos+=4;
      if(n<pos+(int)len) break;
      uchar pl[]; ArrayResize(pl,(int)len);
      for(int i=0;i<(int)len;i++) pl[i]=(uchar)(masked ? (g_lwIn[pos+i]^g_lwIn[mk+(i%4)]) : g_lwIn[pos+i]);
      ArrayRemove(g_lwIn,0,pos+(int)len);
      if(op==0x1 || op==0x0){ if(len>0) LwOnText(CharArrayToString(pl,0,(int)len,CP_UTF8)); }
      else if(op==0x8){ LwDrop("closed by the server"); return; }
      else if(op==0x9) LwFrame(0xA,pl);   // ping -> pong
     }
  }
// Every 25 ms from OnTimer: keep the line while this chart has a trade the card shows (and 2 minutes after), heartbeat
// every 25 s, and stream while a window watches.
void LwService()
  {
   // v9.16 (27 Oct 2026, Nestor wants his Follow account in the Trade Manager - its risk, TP, BE): a Follow account keeps its line, so
   // the app lists it and its settings ("cfg") apply; an order from the app is still refused ("follow" - trade on the Lead), and its
   // trade rows stay off (LiveTick*). Same brake and watch rules as any account.
   if(g_lwOff || g_aside || StringLen(g_syncTokenEff)==0 || MQLInfoInteger(MQL_TESTER)!=0)   // v9.08: + standing aside
     { if(g_lw!=INVALID_HANDLE) LwClose(); return; }
   if(!LwRelayWanted() && LwBraked())   // today's live updates on Supabase are used up: tell the app, close the line, 2-second updates until midnight UTC
     {
      if(g_lw!=INVALID_HANDLE){ if(g_lwState==3) LwText(LwBroadcast("brake","{\"until\":\"utc-midnight\"}")); LwClose(); }
      if(g_lwBrakeSaid!=g_lwDay)
        {
         g_lwBrakeSaid=g_lwDay;
         PrintFormat("Live line: today's live updates are used up (%d) - the live chart updates every 2 s until midnight UTC.",LW_DAY_SENDS);
        }
      return;
     }
   uint now=GetTickCount();
   // v9.00: the line stays up while MT5 is connected, trade or not - Live Charts can ask for this chart's prices any time.
   // An idle line costs only its heartbeat; nothing streams until a window says "watch".
   if(TerminalInfoInteger(TERMINAL_CONNECTED)==0){ if(g_lw!=INVALID_HANDLE) LwClose(); return; }
   if(g_lw==INVALID_HANDLE)
     {
      if(g_lwFailAt!=0 && now-g_lwFailAt<g_lwWait) return;
      LwOpen();
      return;
     }
   LwPump();
   if(g_lw==INVALID_HANDLE) return;
   now=GetTickCount();
   if(g_lwState==1 && now-g_lwAt>6000){ LwDrop("no answer to the upgrade"); return; }
   if(g_lwState==2 && now-g_lwAt>8000){ LwDrop("no answer to the join"); return; }
   if(g_lwState==3 && now-g_lwRx>70000){ LwDrop("silent for 70 s"); return; }   // heartbeats are answered: silence is a dead line
   if(g_lwState>=2 && now-g_lwHb>=25000)
     {
      g_lwHb=now;
      if(!LwText("{\"topic\":\"phoenix\",\"event\":\"heartbeat\",\"payload\":{},\"ref\":\""+LwRef()+"\"}")) return;
     }
   if(g_lwState==3) LwSetSend(false);   // v9.02: a change to the panel's settings, to the app
   if(g_lwState==3){ int al=AlgoOn()?1:0; if(al!=g_lwAl){ if(g_lwAl>=0) g_hiAgain=true; g_lwAl=al; } }   // v9.06: Algo Trading switched in MT5 - the app hears at once
   if(g_lwState==3 && g_hiAgain){ g_hiAgain=false; LwText(LwBroadcast("hi",LwHi())); }   // v9.02: App trading switched on the panel
   if(LwWatched()){ LwStream(); LwStreamPx(); LwStreamHub(); LwStreamQuotes(); LwStreamAcct(); }
  }
// The trade's figures over the line: on any change in the price, the forming candle or a level, at most every
// LwInterval() per position (v9.00: the speed the app asked for; LW_STREAM_MS, once a second, before). Same figures as the database row (LiveTickRead).
void LwStream()
  {
   uint now=GetTickCount();
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk) || !LiveTickMine()) continue;
      LiveTk t; LiveTickRead(tk,t);
      string key=DoubleToString(t.bid,_Digits)+"|"+DoubleToString(t.px,_Digits)+"|"+t.bar+"|"+t.lv+"|"+DoubleToString(t.pnl,2);
      int at=-1;
      for(int k=0;k<ArraySize(g_lwTk);k++) if(g_lwTk[k]==t.posid){ at=k; break; }
      if(at<0)
        {
         int n=ArraySize(g_lwTk);
         if(n>=50){ for(int k=1;k<n;k++){ g_lwTk[k-1]=g_lwTk[k]; g_lwMs[k-1]=g_lwMs[k]; g_lwKey[k-1]=g_lwKey[k]; } n--; }
         ArrayResize(g_lwTk,n+1); ArrayResize(g_lwMs,n+1); ArrayResize(g_lwKey,n+1);
         g_lwTk[n]=t.posid; g_lwMs[n]=0; g_lwKey[n]=""; at=n;
        }
      if(key==g_lwKey[at]) continue;
      if(g_lwMs[at]!=0 && now-g_lwMs[at]<LwInterval()) continue;   // v9.00: the speed the app asked for (every 2 s with a trade open)
      string p=StringFormat("{\"k\":%I64u,\"r\":%s,\"pnl\":%s,\"sl\":%s,\"tp\":%s,\"lad\":\"%s\",\"px\":%s,\"op\":%s,\"rpx\":%s,\"dg\":%d,\"bar\":\"%s\",\"sp\":%s}",
                            t.posid,LiveTickNum(t.r,3),DoubleToString(t.pnl,2),LiveTickNum(t.slr,3),LiveTickNum(t.tpr,3),t.lad,
                            DoubleToString(t.bid,_Digits),DoubleToString(t.op,_Digits),LiveTickNum(t.rpx>0?t.rpx:EMPTY_VALUE,_Digits+1),_Digits,t.bar,LiveTickNum(t.spr,_Digits+1));
      if(!LwText(LwBroadcast("tick",p))) return;
      g_lwMs[at]=now; g_lwKey[at]=key;
      LwCount();
     }
  }

void LiveTickAll()
  {
   if(g_tickOff || StringLen(g_syncTokenEff)==0 || g_copyRole==CR_FOLLOW) return;
   if(ArraySize(g_liveQueue)>0) return;                       // the real events go first
   uint now=GetTickCount();
   bool line=LwJoined();                                       // v8.98: the live line carries the price
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk) || !LiveTickMine()) continue;
      LiveTk t; LiveTickRead(tk,t);
      ulong posid=t.posid;
      string sig=t.lv+"|"+IntegerToString((long)t.bt);
      int at=-1;
      for(int k=0;k<ArraySize(g_tkTk);k++) if(g_tkTk[k]==posid){ at=k; break; }
      if(at<0)
        {
         int n=ArraySize(g_tkTk);
         if(n>=50){ for(int k=1;k<n;k++){ g_tkTk[k-1]=g_tkTk[k]; g_tkPx[k-1]=g_tkPx[k]; g_tkMs[k-1]=g_tkMs[k]; g_tkSig[k-1]=g_tkSig[k]; g_tkBad[k-1]=g_tkBad[k]; g_tkBar[k-1]=g_tkBar[k]; g_tkLv[k-1]=g_tkLv[k]; } n--; }
         ArrayResize(g_tkTk,n+1); ArrayResize(g_tkPx,n+1); ArrayResize(g_tkMs,n+1); ArrayResize(g_tkSig,n+1); ArrayResize(g_tkBad,n+1); ArrayResize(g_tkBar,n+1); ArrayResize(g_tkLv,n+1);
         g_tkTk[n]=posid; g_tkPx[n]=0.0; g_tkMs[n]=0; g_tkSig[n]=""; g_tkBad[n]=false; g_tkBar[n]=""; g_tkLv[n]=""; at=n;
        }
      // v8.89 (Nestor: "why this?"): any change in the price or in the forming candle - its high and low included - goes,
      // still at most every 5 s, so the live chart's candle moves with the market. 8.88 waited for a twentieth of an R,
      // which was enough for the ball on the card's line but left a candle and its wicks standing still.
      bool changed=(sig!=g_tkSig[at]);
      bool moved=(MathAbs(t.px-g_tkPx[at])>=_Point*0.5) || (t.bar!=g_tkBar[at]);
      uint el=now-g_tkMs[at];
      bool due;
      if(line)
        {
         // v8.98: the price and the candle go over the live line while a window watches, so the row only needs a
         // level change (stop, target, ladder - after 1 s) and a refresh every 30 s for a reload, the phone and older windows
         bool lvc=(t.lv!=g_tkLv[at]);
         uint w=g_tkBad[at] ? 5000 : (lvc ? 1000 : 30000);
         due=(g_tkMs[at]==0) || (el>=w && (lvc || moved));
        }
      else
        {
         // v8.90 (Nestor, 5 Oct 2026: "can they be every 2 seconds instead of 5?"): a price / candle move goes every 2 s;
         // a stop / target / ladder change still goes after 1 s, and a failed send still backs off for 5 s.
         uint w=g_tkBad[at] ? 5000 : (changed ? 1000 : 2000);
         due=(changed || moved) && (g_tkMs[at]==0 || el>=w);
        }
      if(!due) continue;
      string body=StringFormat("{\"p_token\":\"%s\",\"p_ticket\":%I64u,\"p_r\":%s,\"p_pnl\":%s,\"p_sl_r\":%s,\"p_tp_r\":%s,\"p_ladder\":\"%s\",\"p_px\":%s,\"p_op\":%s,\"p_rpx\":%s,\"p_digits\":%d,\"p_bar\":\"%s\",\"p_spread\":%s}",
                               g_syncTokenEff,posid,LiveTickNum(t.r,3),DoubleToString(t.pnl,2),LiveTickNum(t.slr,3),LiveTickNum(t.tpr,3),t.lad,
                               DoubleToString(t.bid,_Digits),DoubleToString(t.op,_Digits),LiveTickNum(t.rpx>0?t.rpx:EMPTY_VALUE,_Digits+1),_Digits,t.bar,LiveTickNum(t.spr,_Digits+1));
      bool ok=LiveTickPost(body);
      g_tkMs[at]=now; g_tkBad[at]=!ok;
      if(ok){ g_tkPx[at]=t.px; g_tkSig[at]=sig; g_tkBar[at]=t.bar; g_tkLv[at]=t.lv; }
      if(g_tickOff) return;
     }
  }
// v8.89 (Nestor, 2 Oct 2026: "build the EA chart with lines", "just display the timeframe the trade was executed in"):
// Session Terminal's live chart. Each tick above also carries the chart's price, the entry, 1R in price and the forming candle
// on the trade's own timeframe; and when a new candle starts on that timeframe, its last 240 closed candles go to
// st_live_bars - one call a second at most - for this chart's own symbol, whatever it is (gold, an index, crypto),
// straight from this MT5, so the app's candles are the broker's own and the chart opens with history.
// Times go as UTC seconds (each candle's own broker offset, like the replay backfill). Same rules as the ticks: a
// direct database call checked by the sync token, never the live queue, nothing from a Follow account, a failure
// retried after 30 s.
void LiveBarsAll()
  {
   if(g_tickOff || StringLen(g_syncTokenEff)==0 || g_copyRole==CR_FOLLOW) return;
   if(ArraySize(g_liveQueue)>0) return;                       // the real events go first
   // the timeframes this chart's open trades were taken on (usually one); v8.99 adds M1 while one is open (Nestor, 17 Oct
   // 2026: "on live chart i need to be able to change TF if i want to and also to be able to open up to 4 charts") - the
   // app builds any timeframe's latest candles from the minute ones, on top of the stored history
   int tfs[]; int nt=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      long mg=PositionGetInteger(POSITION_MAGIC);
      if(InpCopyMagic!=InpMagic && mg==InpCopyMagic) continue;   // a copy: the Lead's trade is the card
      int tf=(int)TradeTf((ulong)PositionGetInteger(POSITION_IDENTIFIER));
      bool dup=false;
      for(int q=0;q<nt;q++) if(tfs[q]==tf) dup=true;
      if(!dup){ ArrayResize(tfs,nt+1); tfs[nt]=tf; nt++; }
     }
   if(nt==0){ ArrayResize(g_lbTf,0); ArrayResize(g_lbBar,0); ArrayResize(g_lbMs,0); ArrayResize(g_lbBad,0); return; }   // nothing open here
   if(nt>0)
     {
      bool m1=false; for(int q=0;q<nt;q++) if(tfs[q]==(int)PERIOD_M1) m1=true;
      if(!m1){ ArrayResize(tfs,nt+1); tfs[nt]=(int)PERIOD_M1; nt++; }
     }
   uint now=GetTickCount();
   for(int q=0;q<nt;q++)
     {
      ENUM_TIMEFRAMES tf=(ENUM_TIMEFRAMES)tfs[q];
      int at=-1;
      for(int j=0;j<ArraySize(g_lbTf);j++) if(g_lbTf[j]==tfs[q]){ at=j; break; }   // (v8.99: M1 is in the list too, see above)
      if(at<0)
        {
         at=ArraySize(g_lbTf);
         ArrayResize(g_lbTf,at+1); ArrayResize(g_lbBar,at+1); ArrayResize(g_lbMs,at+1); ArrayResize(g_lbBad,at+1);
         g_lbTf[at]=tfs[q]; g_lbBar[at]=0; g_lbMs[at]=0; g_lbBad[at]=false;
        }
      datetime b=iTime(_Symbol,tf,0);
      if(b==0 || b==g_lbBar[at]) continue;
      if(g_lbBad[at] && now-g_lbMs[at]<30000) continue;
      MqlRates rt[];
      int n=CopyRates(_Symbol,tf,1,LB_BARS,rt);              // the closed candles, oldest first
      if(n<=0) continue;                                      // history still loading: the next second tries again
      string s="";
      for(int k=0;k<n;k++) s+=(k>0?";":"")+LiveBarStr(rt[k].time,rt[k].open,rt[k].high,rt[k].low,rt[k].close);
      string body=StringFormat("{\"p_token\":\"%s\",\"p_symbol\":\"%s\",\"p_tf\":\"%s\",\"p_bars\":\"%s\",\"p_digits\":%d}",
                               g_syncTokenEff,_Symbol,TfName(tf),s,_Digits);
      bool ok=LiveRpcPost("st_live_bars",body);
      g_lbMs[at]=now; g_lbBad[at]=!ok;
      if(ok) g_lbBar[at]=b;
      return;                                                 // one call a second
     }
  }
// Net money P&L of a closed position: profit + swap + commission across all its deals.
double LivePositionPnl(ulong posId)
  {
   if(!HistorySelectByPosition(posId)) return 0.0;
   int n=HistoryDealsTotal(); double pnl=0.0;
   for(int i=0;i<n;i++)
     {
      ulong dt=HistoryDealGetTicket(i);
      if(dt==0) continue;
      pnl += HistoryDealGetDouble(dt,DEAL_PROFIT)
           + HistoryDealGetDouble(dt,DEAL_SWAP)
           + HistoryDealGetDouble(dt,DEAL_COMMISSION);
     }
   return pnl;
  }

void SyncEnqueue(ulong posId)
  {
   if(posId==0 || SyncAlreadyPushed(posId)) return;
   for(int i=0;i<ArraySize(g_syncQueue);i++) if(g_syncQueue[i]==posId) return;
   int n=ArraySize(g_syncQueue); ArrayResize(g_syncQueue,n+1); g_syncQueue[n]=posId;
  }

// v9.23 (Nestor, 4 Nov 2026: "we need to fix these"): the first look after a start covers the account's whole history, so any old trade can be
// imported; the later ones (every 3 minutes, after a reconnect) keep to the recent days. SyncFlush sends a few at a time.
bool g_syncAllDone=false;
void SyncCatchUp()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   datetime recent=TimeCurrent()-(datetime)InpSyncDays*86400;
   if(!HistorySelect(g_syncAllDone ? recent : 0,TimeCurrent())) return;
   int deals=HistoryDealsTotal();
   if(deals>0) g_syncAllDone=true;
   for(int i=0;i<deals;i++)
     {
      ulong dt=HistoryDealGetTicket(i);
      if(dt==0) continue;
      // v8.5: money taken OUT of the account - a payout, usually. Not a trade, so it never
      // joins the position queue; it gets its own, and its own kind of post.
      if(HistoryDealGetInteger(dt,DEAL_TYPE)==DEAL_TYPE_BALANCE)
        {
         if(HistoryDealGetDouble(dt,DEAL_PROFIT)<0 && (datetime)HistoryDealGetInteger(dt,DEAL_TIME)>=recent) BalEnqueue(dt);   // v9.23: an old payout is already in MT5's balance: nothing to ask
         continue;
        }
      long de=HistoryDealGetInteger(dt,DEAL_ENTRY);
      if(de!=DEAL_ENTRY_OUT && de!=DEAL_ENTRY_INOUT && de!=DEAL_ENTRY_OUT_BY) continue;
      ulong posId=(ulong)HistoryDealGetInteger(dt,DEAL_POSITION_ID);
      if(PositionSelectByTicket(posId)) continue;   // still open
      SyncEnqueue(posId);
     }
  }

void SyncFlush(int maxN)
  {
   if(StringLen(g_syncTokenEff)==0) return;
   int done=0;
   while(ArraySize(g_syncQueue)>0 && done<maxN)
     {
      ulong posId=g_syncQueue[0];
      for(int i=1;i<ArraySize(g_syncQueue);i++) g_syncQueue[i-1]=g_syncQueue[i];
      ArrayResize(g_syncQueue,ArraySize(g_syncQueue)-1);
      SyncCollectAndPush(posId);
      done++;
     }
  }

// How far a stop sits from entry on the LOSING side, in price. 0 for no stop, or for a stop at or
// past entry on the winning side (breakeven or locked-in profit: nothing is at risk there).
double AdverseDist(int dir,double entry,double slPx)
  {
   if(slPx<=0 || entry<=0) return 0.0;
   double d=(dir>0) ? entry-slPx : slPx-entry;
   return (d>0) ? d : 0.0;
  }

// Money lost, in the account currency, if a position of this size is stopped out at slPx.
// OrderCalcProfit does the currency conversion the broker would; the tick-value sum is the
// fallback for a symbol it cannot price. 0 when there is no stop on the losing side.
double RiskAtStop(string sym,int dir,double lots,double entry,double slPx)
  {
   if(lots<=0 || AdverseDist(dir,entry,slPx)<=0) return 0.0;
   double p=0.0;
   if(OrderCalcProfit(dir>0?ORDER_TYPE_BUY:ORDER_TYPE_SELL,sym,lots,entry,slPx,p) && p<0) return -p;
   double tv=SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_VALUE), ts=SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_SIZE);
   if(tv>0 && ts>0) return AdverseDist(dir,entry,slPx)/ts*tv*lots;
   return 0.0;
  }

// v8.6: size and money at risk for the live "open" event, so the app can notice risk RAISED after
// a loss. risk = money lost at the current stop; before the stop is on the position (the EA
// re-anchors it a moment after the fill) it is the risk the trade was sized for, when the EA placed
// it. Omitted when neither is known. The app keeps the largest value it sees per trade, so a stop
// later moved to break-even (risk 0, so omitted) never erases the risk the trade was taken with.
string LiveSizeJson(string sym,int dir,double lots,double entry,double slPx,double planned)
  {
   // v8.86: the account login, so Session Terminal judges a trade by ITS account's rules (phone nudges, trade alerts).
   string j=",\"login\":\""+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"\"";
   if(lots>0) j+=",\"lots\":"+DoubleToString(lots,2);
   double risk=RiskAtStop(sym,dir,lots,entry,slPx);
   if(risk<=0 && planned>0) risk=planned;
   if(risk>0) j+=",\"risk\":"+DoubleToString(risk,2);
   return j;
  }

// Pip size for an arbitrary symbol (handles 3/5-digit fractional pricing).
double SymbolPipFor(string sym)
  {
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT);
   if(pt<=0) return g_pip;
   return DistUnitSize(sym);   // pips on forex, points on gold and indices - see DistUnitFor
  }


//============================================================================
//  POST-MORTEM  (v3.2)
//----------------------------------------------------------------------------
//  What price did AFTER the trade - replayed from M1 bars.
//
//  Because it reads BARS and not live ticks, it does not need MT5 to have been
//  running at the time, survives a restart, and can be run over trades that
//  closed long ago. That removes the "leave the terminal open" limitation the
//  live MFE tracker has.
//
//  WINNER -> how much further did it run before retracing to the stop where you
//            had actually left it?          = POTENTIAL R (what was on the table)
//  LOSER  -> how deep did it go against you before reversing, and did it then
//            reach your TP?                 = the stop you would have NEEDED
//
//  Both replays start at ENTRY and stop at (stop touched | TP touched | end of
//  the trading day). The bound matters: given long enough, price reaches every
//  level, and "it would have come back" becomes true of everything.
//
//  HONEST LIMIT: an M1 bar tells us its high and its low, but not which came
//  first. When one bar contains BOTH the level that saves the trade and the
//  level that kills it, we assume the ADVERSE one came first. So Potential R is
//  understated and the required stop is overstated. The numbers will never
//  flatter you.
//============================================================================

// Pending post-mortems live in a file, not GlobalVariables: we need the symbol,
// and GlobalVariables hold doubles only.
string PM_FILE = "MMPostMortem.csv";

// End of the trading day the trade closed on, in SERVER time.
datetime PM_EndOfDay(datetime t)
  {
   MqlDateTime d; TimeToStruct(t,d);
   d.hour=23; d.min=59; d.sec=59;
   return StructToTime(d);
  }

// Queue a closed position for replay. Called at close, resolved later - the
// window usually needs bars that do not exist yet.
void PM_Queue(ulong posId,string sym,int dir,double entry,double slPrice,
              double tpPrice,double slPips,datetime openT,datetime closeT,double pnl,
              datetime beT)
  {
   if(StringLen(g_syncTokenEff)==0) return;
   if(slPips<=0) return;                        // no risk distance = no R to speak of
   int h=FileOpen(PM_FILE,FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
   if(h==INVALID_HANDLE) return;
   FileSeek(h,0,SEEK_END);
   FileWrite(h,(string)posId,sym,(string)dir,
             DoubleToString(entry,8),DoubleToString(slPrice,8),DoubleToString(tpPrice,8),
             DoubleToString(slPips,2),(string)(long)openT,(string)(long)closeT,
             DoubleToString(pnl,2),(string)(long)beT);
   FileClose(h);
  }

// Replay one trade. Returns false if the window has not resolved yet (bars still
// to come) - the caller leaves it queued and tries again later.
//
// BOTH questions are answered for EVERY trade - win, loss and breakeven alike. They
// are not a win/loss split, they are two independent counterfactuals:
//
//   POTENTIAL  entry -> until the stop you actually left it on is touched.
//              The peak in your favour along the way = what was on the table.
//              A winner left some behind. A BREAKEVEN left ALL of it behind - which is
//              exactly the number you cannot see today. Even a loser may have run your
//              way first.
//
//   REQUIRED   entry -> until your TP is touched.
//              The deepest point against you along the way = the stop that would have
//              survived the trade. For a loser: would a wider stop have SAVED it. For a
//              breakeven: would leaving the stop alone have got you paid. For a winner:
//              how close you came to being stopped out anyway.
//
// Splitting on pnl>0 would have been wrong twice over: a breakeven would fall into the
// loser branch, and a breakeven closed with commission (pnl = -6.57) would be counted as
// an outright loss on the strength of its fees.
// The stop-move history, as the post-mortem needs it: SERVER time, oldest first, so a replay can
// ask "where was the stop at this bar" instead of assuming it never moved again.
//
// MoveLog stores UTC - its own note explains why: TimeCurrent() is broker time and stamped an
// 08:00 move as 11:00 on a UTC+3 server. CopyRates hands back SERVER time. So the offset goes back
// on HERE, or every comparison below is out by the server's offset, which on this broker is three
// hours - long enough to land in a different part of the day and answer with the wrong bar.
//
// Bounded by a plain 64 rather than MM_MOVE_MAX: that #define lives further down the file, and a
// preprocessor symbol has to appear before the line that uses it. 64 is far above the real cap and
// only exists so a corrupt count cannot spin this loop.
int PM_LoadStopMoves(ulong posId,datetime &mt[],double &mp[])
  {
   string sk="MMD_"+(string)posId+"_";
   string ck=sk+"shn";
   int n=GlobalVariableCheck(ck)?(int)GlobalVariableGet(ck):0;
   if(n<=0) return 0;
   if(n>64) n=64;
   ArrayResize(mt,n); ArrayResize(mp,n);
   int k=0;
   for(int i=0;i<n;i++)
     {
      string tkey=sk+"sh"+(string)i+"t", pkey=sk+"sh"+(string)i+"p";
      if(!GlobalVariableCheck(tkey) || !GlobalVariableCheck(pkey)) continue;
      mt[k]=(datetime)((long)GlobalVariableGet(tkey)+BrokerOff());   // UTC -> server
      mp[k]=GlobalVariableGet(pkey);
      k++;
     }
   ArrayResize(mt,k); ArrayResize(mp,k);
   return k;
  }

bool PM_Replay(ulong posId,string sym,int dir,double entry,double slPrice,double tpPrice,
               double slPips,datetime openT,datetime closeT,double pnl,datetime beT,
               double &potPips,double &potR,double &reqSlPips,int &wouldWin,
               double &beSlackPips,double &beClearPips,double &beClearR)
  {
   potPips=0; potR=0; reqSlPips=0; wouldWin=0; beSlackPips=0;
   // -9999 = "not applicable" (no TP, or the stop never moved to BE). The pusher omits the
   // fields entirely in that case, so the column stays NULL rather than claiming zero
   // clearance on a trade the question does not apply to.
   beClearPips=-9999; beClearR=-9999;

   double pip=SymbolPipFor(sym);
   if(pip<=0) return false;

   datetime eod=PM_EndOfDay(closeT);
   datetime upto=(TimeCurrent()<eod)?TimeCurrent():eod;

   MqlRates r[];
   int n=CopyRates(sym,PERIOD_M1,openT,upto,r);
   if(n<=0) return (TimeCurrent()>=eod);        // no bars at all: give up once the day is done

   double bestFav=0, worstAdv=0, beAdv=0;
   // beAdv above is clamped at 0, so it only ever records price CROSSING entry - which is
   // why it reads zero on every winner. beAdvSigned is the same measurement with the clamp
   // removed: it keeps the largest advP even when every one is negative, i.e. when price
   // stayed on the profit side throughout. Negated, that is the CLOSEST price came to entry
   // after the BE move - the room a wider BE offset would have eaten into.
   // Kept as a separate accumulator on purpose: be_slack_pips keeps its exact meaning.
   double beAdvSigned=-1e9;

   // THE POTENTIAL WINDOW CLOSES AT YOUR BREAKEVEN STOP - where it ACTUALLY sat, which is
   // not always the entry price. The EA offsets the BE stop (g_beOffset), so it can sit a
   // pip or two beyond entry. Closing the window at entry would keep counting the peak on a
   // trade you had already been stopped out of - crediting you with a run you never held.
   //
   //   BE   -> the stop that took you out. How far it ran before turning back and hitting it.
   //   WIN  -> TP filled, so the stop was never touched. The counterfactual: had you held,
   //           where would it have stopped you? At the same BE stop you had set.
   //
   // Falls back to entry when no stop was ever moved up (nothing better to assume).
   double bePrice=entry;
   if(slPrice>0)
     {
      bool atOrBeyondBE=(dir>0) ? (slPrice>=entry) : (slPrice<=entry);
      if(atOrBeyondBE) bePrice=slPrice;          // the real BE stop, offset included
     }
   /* The stop as it really moved, so the window below can close on the stop that was in force
      rather than on one the trade wore for six minutes. curSL starts at the ORIGINAL stop - what
      was protecting the trade before any move landed. With no history at all we keep the old
      latched-BE test: measuring against the original stop there would credit a trade that really
      was stopped out at breakeven with everything it did afterwards, and a missing history is not
      evidence that the stop never moved. */
   datetime mvT[]; double mvP[];
   int  mvN=PM_LoadStopMoves(posId,mvT,mvP), mvI=0;
   bool haveMoves=(mvN>0);
   double curSL=(slPips>0)? (entry - dir*slPips*pip) : bePrice;

   bool favOpen=true;
   bool   advOpen=(tpPrice>0);                  // no TP set        -> nothing to test against
   bool   beOpen =(tpPrice>0 && beT>0);         // stop never went to BE -> question does not arise

   for(int i=0;i<n;i++)
     {
      // This bar's extremes, in pips from entry.
      double favP,advP;
      if(dir>0)                                  // long
        { favP=(r[i].high-entry)/pip;  advP=(entry-r[i].low )/pip; }
      else                                       // short
        { favP=(entry-r[i].low )/pip;  advP=(r[i].high-entry)/pip; }

      // --- what was on the table -------------------------------------------
      if(favOpen)
        {
         // ADVERSE FIRST. A bar holds a high and a low but not their order, so when one
         // minute contains both the return to entry and a new peak, we count the return.
         // A peak we might not have lived to see is not credited to you.
         //
         // The first bar is exempt: price is AT entry when the trade opens, so testing it
         // would close the window instantly on every single trade.
         // The first bar is exempt: price sits AT entry when the trade opens, so testing it
         // would slam the window shut on every trade before it had moved anywhere.
         //
         // ...and against the stop that was ACTUALLY IN FORCE at this bar, walked forward
         // through the move history rather than latched on the first breakeven touch.
         //
         // beT never cleared. So a stop nudged to breakeven and moved straight back off it -
         // ticket 166207851 wore BE for six minutes of a four-hour trade and finished at 2.9
         // pips of real risk - went on being tested against the BE price for the rest of the
         // replay. Price wobbled back through entry soon after, which is exactly WHY the stop
         // was moved away, and the window shut at 3.2 pips on a trade that reached 46.
         //
         // A stop price of 0 is a REMOVAL, kept deliberately by MoveLog, and a stop that is not
         // there cannot close the window - hence the curSL>0 test.
         bool slHit;
         if(haveMoves)
           {
            while(mvI<mvN && mvT[mvI]<=r[i].time){ curSL=mvP[mvI]; mvI++; }
            slHit = (i>0) && (curSL>0) && ((dir>0) ? (r[i].low<=curSL) : (r[i].high>=curSL));
           }
         else
           {
            // No history: keep exactly what this did before, for the reason above the load.
            bool beLive = (beT<=0) || (r[i].time>=beT);
            slHit = (i>0) && beLive && ((dir>0) ? (r[i].low<=bePrice) : (r[i].high>=bePrice));
           }
         if(slHit) favOpen=false;
         else if(favP>bestFav) bestFav=favP;
        }

      // --- the stop that would have survived (the ORIGINAL stop) ------------
      if(advOpen)
        {
         // Same rule, same direction of caution: the trough counts before the TP does.
         if(advP>worstAdv) worstAdv=advP;
         bool tpHit=(dir>0) ? (r[i].high>=tpPrice) : (r[i].low<=tpPrice);
         if(tpHit){ wouldWin=1; advOpen=false; }
        }

      // --- the room the BE STOP needed (a different question) ---------------
      // Counted only from the moment the stop actually moved to breakeven. Anything before
      // that belongs to the original stop, which survived it - blaming the BE stop for it
      // would be measuring a stop that was not yet there.
      if(beOpen && r[i].time>=beT)
        {
         if(advP>beAdv) beAdv=advP;
         if(advP>beAdvSigned) beAdvSigned=advP;   // unclamped: survives an all-negative run
         bool tpHit=(dir>0) ? (r[i].high>=tpPrice) : (r[i].low<=tpPrice);
         if(tpHit) beOpen=false;
        }

      if(!favOpen && !advOpen && !beOpen) break;  // every question answered
     }

   // Still open and the day is not over: more bars are coming. Come back later.
   if((favOpen || advOpen || beOpen) && TimeCurrent()<eod) return false;

   if(slPrice>0)
     {
      potPips=bestFav;
      potR   =(slPips>0)? bestFav/slPips : 0.0;
     }
   if(tpPrice>0)
     {
      reqSlPips=worstAdv;                        // the ORIGINAL stop that would have survived it
      if(beT>0) beSlackPips=beAdv;               // the room the BE stop needed, from the move onwards
      // How much CLEARANCE the BE stop had: the closest price came to entry after the move,
      // measured on the profit side. Positive = never reached entry, and this many pips is
      // the largest BE offset that would still have survived. Negative = price crossed entry
      // (only possible when the stop itself sat beyond it). A trade whose window held no bars
      // leaves beAdvSigned at its sentinel and stays "not applicable".
      if(beT>0 && beAdvSigned>-1e8)
        {
         beClearPips=-beAdvSigned;
         beClearR   =(slPips>0)? beClearPips/slPips : 0.0;
        }
     }

   return true;
  }


//----------------------------------------------------------------------------
//  BE-TIMING SIMULATION
//
//  "Should I move to breakeven at 2R instead of 1R?" cannot be answered from a summary
//  number. The answer depends on the PATH: whether price reached the trigger at all, what
//  it did afterwards, and which stop was in force when it turned.
//
//  So we replay the trade once per candidate rule and record what it would have been WORTH.
//  Each rule is: leave the original stop in place until price reaches T x R in your favour,
//  then move the stop to breakeven (with your own offset). The ladder:
//
//     index 0 = never move to BE at all   (a real strategy, and a real candidate)
//     index 1..6 = move at 0.5R, 1R, 1.5R, 2R, 2.5R, 3R
//
//  The result for each is an R multiple:
//     -1     stopped at the original stop
//      0     scratched at the breakeven stop
//     +tpR   reached your take-profit
//     mark   still open at the end of the day: valued at the closing price
//
//  This runs over EVERY trade, not just the breakevens. A loser that ran +0.6R before it
//  turned would have SCRATCHED under a 0.5R rule. A winner that dipped after 1R would have
//  been stopped FLAT under a 1R rule. Changing the rule changes every trade, so every trade
//  has to be replayed - which is exactly why a summary statistic could never answer this.
//----------------------------------------------------------------------------
#define PM_BE_LEVELS 7
double PM_BE_LADDER[PM_BE_LEVELS] = {-1.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0};   // -1 = never

// Replay one trade under one BE rule. Returns the R it would have been worth.
double PM_SimOneBE(MqlRates &r[],int n,int dir,double entry,double slPrice,double tpPrice,
                   double slDist,double beOffsetPx,double trigR)
  {
   if(slDist<=0) return 0.0;

   double stop   = slPrice;      // the original stop, until the rule moves it
   bool   moved  = (trigR<0);    // "never" = the rule never fires
   if(trigR<0) moved=true;       // treat as already-decided: the stop simply never moves
   bool   atBE   = false;

   for(int i=0;i<n;i++)
     {
      double favP,advP;
      if(dir>0){ favP=r[i].high-entry;  advP=entry-r[i].low;  }
      else     { favP=entry-r[i].low;   advP=r[i].high-entry; }

      // ADVERSE FIRST, as everywhere else: within one bar we cannot know the order, so we
      // resolve the stop before we grant the trigger or the target. The simulation will
      // never flatter a rule.
      bool stopHit=(dir>0) ? (r[i].low<=stop) : (r[i].high>=stop);
      if(stopHit) return atBE ? 0.0 : -1.0;

      bool tpHit=(tpPrice>0) && ((dir>0) ? (r[i].high>=tpPrice) : (r[i].low<=tpPrice));
      if(tpHit) return (tpPrice>0) ? MathAbs(tpPrice-entry)/slDist : 0.0;

      // Did this bar reach the trigger? If so the stop moves to BE from the NEXT bar - we
      // do not let it protect the very bar in which it was armed.
      if(!atBE && trigR>0 && (favP/slDist)>=trigR)
        {
         stop = entry + dir*beOffsetPx;
         atBE = true;
        }
     }

   // Still open at the end of the day: value it at the last close. You were in it; this is
   // what it was worth.
   double last=r[n-1].close;
   return (dir>0) ? (last-entry)/slDist : (entry-last)/slDist;
  }

// Every rule, for one trade. Returns a JSON array for the app.
string PM_SimBE(string sym,int dir,double entry,double slPrice,double tpPrice,double slPips,
                datetime openT,datetime closeT)
  {
   double pip=SymbolPipFor(sym);
   if(pip<=0 || slPips<=0) return "";

   datetime eod=PM_EndOfDay(closeT);
   datetime upto=(TimeCurrent()<eod)?TimeCurrent():eod;

   MqlRates r[];
   int n=CopyRates(sym,PERIOD_M1,openT,upto,r);
   if(n<=0) return "";

   double slDist   = slPips*pip;
   // Your own BE offset, not an assumed zero - and read in the SAME unit the live stop
   // uses, or the simulation would grade a rule you do not trade.
   double beOffPx  = (g_beOffMode==BEOFF_BY_RR) ? g_beOffset*slDist : g_beOffset*pip;

   string out="[";
   for(int k=0;k<PM_BE_LEVELS;k++)
     {
      double rr=PM_SimOneBE(r,n,dir,entry,slPrice,tpPrice,slDist,beOffPx,PM_BE_LADDER[k]);
      out+=DoubleToString(rr,2);
      if(k<PM_BE_LEVELS-1) out+=",";
     }
   out+="]";
   return out;
  }

//----------------------------------------------------------------------------
//  BE-OFFSET SIMULATION
//
//  A different question from the ladder above. That one varies WHEN the stop moves and
//  always moves it to breakeven. This one keeps the move exactly where it really happened
//  - your own discretionary beT, when price took the previous high or low - and varies
//  WHERE the stop goes: entry, or some distance the far side of it.
//
//  Moving to entry means a retest scratches you and you still pay the costs. Moving to
//  +0.5R banks a small win instead. The cost of that is the trades it takes you out of
//  that would have gone on to pay. This measures exactly that cost.
//
//  Two rules make the answer honest, both from the trader:
//
//  1. SPREAD. A stop is filled by the broker, not by the mid. A long exits on the BID, so
//     the bar low is already the right number. A SHORT exits on the ASK, which sits a
//     spread above the plotted bid - so a short's stop can be taken by a bar whose high
//     never reached it. MqlRates carries the real spread for that minute, so we use it
//     rather than assuming. Miss the stop by 0.2 with 0.3 of spread and you were filled.
//
//  2. THE TP MUST BE REACHABLE. Being stopped at +0.5R only COSTS you if the trade would
//     really have paid. If price would have run past your ORIGINAL stop before reaching
//     the target, you were never going to hold it that far - you would have been stopped
//     for a full loss instead. Those cases are not counted. Within a bar the original stop
//     is tested before the target, so an ambiguous minute counts against the finding.
//
//  Per offset the replay returns the R it would have been worth, and a flag: 1 = this
//  offset stopped the trade and the target was then validly reached. Summed over winners,
//  that flag count IS the answer to "how many would this have cost me".
//----------------------------------------------------------------------------
// Every lock-in level from break-even to +1R in 0.05R steps. The rule each rung models is
// "as soon as the trade is X R in profit, move the stop to entry + X R" - so the rung IS both
// the trigger and the offset, which is what makes it self-contained and runnable on EVERY trade
// rather than only ones where a BE move actually happened.
//
// Rung 0 (+0R) is the exception, because "move to entry the moment you are at entry" never
// fires: it triggers at PM_OFF_BE_TRIG instead and moves the stop to entry exactly. That is
// plain break-even - the thing most people mean by "I moved to BE".
#define PM_OFF_LEVELS 21
#define PM_OFF_BE_TRIG 0.10   // R in profit that arms the +0R (pure break-even) rung
double PM_OFF_LADDER[PM_OFF_LEVELS]={0.00,0.05,0.10,0.15,0.20,0.25,0.30,0.35,0.40,0.45,0.50,
                                     0.55,0.60,0.65,0.70,0.75,0.80,0.85,0.90,0.95,1.00};

// Replay one trade under one BE-offset. Returns R; sets missed=1 when this offset
// stopped the trade and the TP was then validly reached.
// offR<0 means "never move the stop" - the do-nothing baseline every rung is judged against.
double PM_SimOneOffset(MqlRates &r[],int n,int dir,double entry,double origSl,double tpPrice,
                       double slDist,double pt,double offR,int &missed)
  {
   missed=0;
   if(slDist<=0) return 0.0;
   double stop=origSl;
   bool   moved=(offR<0);                             // baseline: treat as already settled
   // Arm at the rung itself, so this runs on EVERY trade rather than only ones where a BE move
   // actually happened. +0R would never arm against itself, so it uses the small trigger above.
   double trigR=(offR<0) ? 0.0 : ((offR<=0.0) ? PM_OFF_BE_TRIG : offR);
   double offPx=(offR<0) ? 0.0 : offR*slDist;

   for(int i=0;i<n;i++)
     {
      double sp=r[i].spread*pt;                       // this minute's real spread, in price
      // Fill side: a long is closed on the bid (bars are bid), a short on the ask.
      double advPx=(dir>0) ? r[i].low : (r[i].high+sp);
      double favPx=(dir>0) ? r[i].high : (r[i].low+sp);

      // Armed by price reaching the rung. The stop protects only from the NEXT bar, so a rung
      // can never be stopped out by the very bar that armed it.
      double favR=((dir>0) ? (favPx-entry) : (entry-favPx))/slDist;
      if(!moved && offR>=0.0 && favR>=trigR){ stop=entry+dir*offPx; moved=true; continue; }

      bool stopHit=(dir>0) ? (advPx<=stop) : (advPx>=stop);
      if(stopHit)
        {
         if(!moved) return -1.0;                      // original stop: a full loss
         // Stopped at the offset. Would it have paid? Scan on: the ORIGINAL stop is tested
         // before the target, so a bar holding both counts against the finding.
         for(int j=i;j<n;j++)
           {
            double sp2=r[j].spread*pt;
            double adv2=(dir>0) ? r[j].low : (r[j].high+sp2);
            double fav2=(dir>0) ? r[j].high : (r[j].low+sp2);
            bool origHit=(dir>0) ? (adv2<=origSl) : (adv2>=origSl);
            if(origHit) break;                        // never going to hold it that far
            bool tpLater=(tpPrice>0) && ((dir>0) ? (fav2>=tpPrice) : (fav2<=tpPrice));
            if(tpLater){ missed=1; break; }
           }
         return (dir>0) ? (stop-entry)/slDist : (entry-stop)/slDist;
        }

      bool tpHit=(tpPrice>0) && ((dir>0) ? (favPx>=tpPrice) : (favPx<=tpPrice));
      if(tpHit) return MathAbs(tpPrice-entry)/slDist;
     }

   double last=r[n-1].close;
   return (dir>0) ? (last-entry)/slDist : (entry-last)/slDist;
  }

// Every offset, for one trade. Two JSON arrays: the R values, and the missed-TP flags.
// outNoBe = the R this trade would have been worth with the stop NEVER moved: the do-nothing
// baseline. Without it the ladder says which lock-in level is least bad, but not whether locking
// in at all beats leaving the original stop alone - which is the actual question.
void PM_SimOffsets(string sym,int dir,double entry,double origSl,double tpPrice,double slPips,
                   datetime openT,datetime closeT,string &outR,string &outMissed,string &outNoBe)
  {
   outR=""; outMissed=""; outNoBe="";
   double pip=SymbolPipFor(sym);
   double pt =SymbolInfoDouble(sym,SYMBOL_POINT);
   // beT is no longer required: every rung arms itself off the price path, so this now runs on
   // EVERY trade - including the ones never moved to BE, where "what if I had?" is the whole
   // question. A trade with no target still runs; only the missed-a-TP flag needs one.
   if(pip<=0 || pt<=0 || slPips<=0) return;

   datetime eod=PM_EndOfDay(closeT);
   datetime upto=(TimeCurrent()<eod)?TimeCurrent():eod;
   MqlRates r[];
   int n=CopyRates(sym,PERIOD_M1,openT,upto,r);
   if(n<=0) return;

   double slDist=slPips*pip;
   string a="[", b="[";
   for(int k=0;k<PM_OFF_LEVELS;k++)
     {
      int miss=0;
      double rr=PM_SimOneOffset(r,n,dir,entry,origSl,tpPrice,slDist,pt,PM_OFF_LADDER[k],miss);
      a+=DoubleToString(rr,2); b+=IntegerToString(miss);
      if(k<PM_OFF_LEVELS-1){ a+=","; b+=","; }
     }
   outR=a+"]"; outMissed=b+"]";
   int _m=0;
   outNoBe=DoubleToString(PM_SimOneOffset(r,n,dir,entry,origSl,tpPrice,slDist,pt,-1.0,_m),2);
  }

//----------------------------------------------------------------------------
//  SPREAD SERIES  (for the app's Trade Replay)
//
//  MqlRates carries the broker's REAL spread for every M1 bar, in points - the same
//  field the BE replay above already trusts to decide whether a stop would have filled.
//  The app's replay draws TradingView candles, which know nothing about YOUR broker's
//  spread, so without this it cannot answer "what was the spread costing me at that
//  moment" - the question the terminal answers live in its corner readout.
//
//  Emitted as [[epoch,pips],...] and NOT as a bare array of values: M1 bars are absent
//  over weekends, holidays and thin liquidity, so a positional array would silently
//  shift every later reading onto the wrong minute. Pairing each value with its own bar
//  time makes a gap a gap instead of a lie.
//
//  Pips, not points, so it matches what the terminal shows the trader (EURUSD 3 points
//  reads as 0.3 there, and must read as 0.3 in the replay too).
//----------------------------------------------------------------------------
#define PM_SPREAD_MAX 1440          // one day of minutes - bounds a trade left open for weeks

// ---- LIVE spread log -------------------------------------------------------------------------
// MqlRates.spread is not populated for historical M1 bars by most brokers - it carries a real value
// only on the live bar. Reading it back after the close therefore measured nothing, which is why
// every stored series came out 0.0 with the odd stray 0.1. The spread has to be SAMPLED while the
// trade runs, so this keeps a rolling per-minute log of the chart symbol and the close reads its
// window out of it. 720 minutes is twelve hours - longer than any session, and two arrays of 720
// cost nothing.
#define SP_LOG_MAX 720
datetime g_spT[SP_LOG_MAX];
double   g_spV[SP_LOG_MAX];
int      g_spN=0;
datetime g_spLastMin=0;
void SpreadLogSample()
  {
   datetime now=TimeCurrent();
   datetime m=(datetime)((now/60)*60);
   if(m==g_spLastMin) return;                       // one sample a minute is plenty
   g_spLastMin=m;
   double pip=SymbolPipFor(_Symbol);
   double pt =SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   if(pip<=0 || pt<=0) return;
   double sp=(double)SymbolInfoInteger(_Symbol,SYMBOL_SPREAD)*pt/pip;
   if(g_spN<SP_LOG_MAX){ g_spT[g_spN]=m; g_spV[g_spN]=sp; g_spN++; return; }
   for(int i=1;i<SP_LOG_MAX;i++){ g_spT[i-1]=g_spT[i]; g_spV[i-1]=g_spV[i]; }
   g_spT[SP_LOG_MAX-1]=m; g_spV[SP_LOG_MAX-1]=sp;
  }
// The trade's window out of the live log. Empty when the EA was not running for it - a restart
// mid-trade, or a trade that closed before this build - so the caller can fall back.
string SpreadLogSeries(datetime openT,datetime closeT)
  {
   if(g_spN<=0) return "";
   string s="["; int used=0;
   for(int i=0;i<g_spN;i++)
     {
      if(g_spT[i]<openT-60 || g_spT[i]>closeT+60) continue;
      if(used>0) s+=",";
      s+=StringFormat("[%I64d,%s]",(long)g_spT[i],DoubleToString(g_spV[i],2));
      used++;
      if(used>=PM_SPREAD_MAX) break;
     }
   if(used<=0) return "";
   return s+"]";
  }
string PM_SpreadSeries(string sym,datetime openT,datetime closeT)
  {
   double pip=SymbolPipFor(sym);
   double pt =SymbolInfoDouble(sym,SYMBOL_POINT);
   if(pip<=0 || pt<=0) return "";
   // Sampled values first. The bar path below is only a fallback for a trade this EA did not sit
   // through, and is expected to be all zeros on most brokers.
   MqlRates r[];
   int n=CopyRates(sym,PERIOD_M1,openT,closeT,r);
   // Sampled values first - but only where the EA was actually running. A PC that slept mid-trade
   // left a hole (18 Sep: samples stop at 10:42, the trade closed 12:16), and the live log used to
   // win outright, hole and all. Now every minute WITHOUT a sample takes the broker's own M1 bar
   // spread - only when that is a real reading (> 0; most brokers leave it at zero, and a fake
   // 0.0 would be worse than the honest gap the replay shows as "-").
   if(sym==_Symbol && g_spN>0)
     {
      string out="["; int used=0; int j=0;
      for(int i=0;i<g_spN;i++)
        {
         if(g_spT[i]<openT-60 || g_spT[i]>closeT+60) continue;
         // bars strictly before this sample's minute that have no sample of their own
         while(j<n && r[j].time<g_spT[i])
           {
            if(r[j].spread>0 && used<PM_SPREAD_MAX){ if(used>0) out+=","; out+=StringFormat("[%I64d,%s]",(long)r[j].time,DoubleToString(r[j].spread*pt/pip,2)); used++; }
            j++;
           }
         if(j<n && r[j].time==g_spT[i]) j++;   // this minute is sampled - the sample wins
         if(used<PM_SPREAD_MAX){ if(used>0) out+=","; out+=StringFormat("[%I64d,%s]",(long)g_spT[i],DoubleToString(g_spV[i],2)); used++; }
        }
      for(;j<n;j++)
         if(r[j].spread>0 && used<PM_SPREAD_MAX){ if(used>0) out+=","; out+=StringFormat("[%I64d,%s]",(long)r[j].time,DoubleToString(r[j].spread*pt/pip,2)); used++; }
      if(used>0) return out+"]";
     }
   if(n<=0) return "";
   if(n>PM_SPREAD_MAX) n=PM_SPREAD_MAX;
   string s="[";
   for(int i=0;i<n;i++)
     {
      if(i>0) s+=",";
      s+=StringFormat("[%I64d,%s]",(long)r[i].time,DoubleToString(r[i].spread*pt/pip,2));
     }
   return s+"]";
  }

// Push the replay result for a trade already sent at close. The endpoint upserts
// on ticket, so this UPDATES that row rather than adding a second one.
bool PM_Push(ulong posId,double potPips,double potR,double reqSlPips,int wouldWin,
             double beSlackPips,double beClearPips,double beClearR,string beSim,
             string beOffR,string beOffMissed,string spreadSeries,string noBeR)
  {
   // Every trade carries both answers. The APP decides which to show, from its own
   // Win/Lose/BE result - a decision the EA cannot make honestly, because a breakeven
   // closed with commission looks like a loss from the P&L alone.
   string json=StringFormat(
      "{\"token\":\"%s\",\"ticket\":%I64u,\"pot_pips\":%s,\"pot_r\":%s,"
      "\"req_sl_pips\":%s,\"be_slack_pips\":%s,\"would_have_won\":%s",
      g_syncTokenEff,posId,
      DoubleToString(potPips,1),DoubleToString(potR,2),
      DoubleToString(reqSlPips,1),DoubleToString(beSlackPips,1),
      (wouldWin?"true":"false"));
   // Omitted entirely when the question does not apply (no TP, or the stop never moved to
   // BE), so the columns stay NULL instead of reading as "zero clearance".
   if(beClearPips>-9000)
      json+=StringFormat(",\"be_clear_pips\":%s,\"be_clear_r\":%s",
                         DoubleToString(beClearPips,1),DoubleToString(beClearR,2));
   if(StringLen(beSim)>0) json+=",\"be_sim\":"+beSim;   // what each BE rule would have been worth
   // What each BE OFFSET would have been worth, and which of them cost a real target.
   if(StringLen(beOffR)>0)      json+=",\"be_off_r\":"+beOffR;
   if(StringLen(beOffMissed)>0) json+=",\"be_off_missed\":"+beOffMissed;
   // The broker's real spread, minute by minute, for the life of the trade.
   if(StringLen(spreadSeries)>0) json+=",\"spread\":"+spreadSeries;
   if(StringLen(noBeR)>0)        json+=",\"no_be_r\":"+noBeR;
   json+="}";
   return SyncPost(json);
  }

// Work the queue. Anything still unresolved stays in the file for next time.
void PM_Sweep()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   if(!FileIsExist(PM_FILE)) return;

   int h=FileOpen(PM_FILE,FILE_READ|FILE_CSV|FILE_ANSI|FILE_SHARE_READ|FILE_SHARE_WRITE,',');
   if(h==INVALID_HANDLE) return;

   string keep[];     // rows that have not resolved yet
   int kept=0;
   ArrayResize(keep,0);
   // BOUND THE WORK PER SWEEP. This loop used to replay and PUSH every resolved row in one
   // call: 4 CopyRates passes plus a blocking 5s WebRequest each. MQL5 gives an EA ONE event
   // thread, so N backlogged trades meant N sequential 5s blocks inside a single OnTick, re-run
   // every M1 bar - the whole EA frozen, OnTimer events dropped (they are not queued), the
   // Candle/Spread label and the preview lines stuck at whatever the price was when it began.
   // That is the 2026-08-20 incident. CE_Sweep already had this cap; this one never did.
   int done=0;                 // at most ONE push per sweep, like CE_Sweep
   bool pushDead=false;        // one failure => the endpoint is down for all of them: stop trying

   while(!FileIsEnding(h))
     {
      string sPos =FileReadString(h); if(StringLen(sPos)==0) break;
      string sSym =FileReadString(h);
      string sDir =FileReadString(h);
      string sEnt =FileReadString(h);
      string sSl  =FileReadString(h);
      string sTp  =FileReadString(h);
      string sSlp =FileReadString(h);
      string sOpen=FileReadString(h);
      string sClose=FileReadString(h);
      string sPnl =FileReadString(h);
      string sBet =FileReadString(h);

      ulong    posId=(ulong)StringToInteger(sPos);
      int      dir  =(int)StringToInteger(sDir);
      double   entry=StringToDouble(sEnt);
      double   slPr =StringToDouble(sSl);
      double   tpPr =StringToDouble(sTp);
      double   slPip=StringToDouble(sSlp);
      datetime openT =(datetime)StringToInteger(sOpen);
      datetime closeT=(datetime)StringToInteger(sClose);
      double   pnl  =StringToDouble(sPnl);
      datetime beT  =(datetime)StringToInteger(sBet);

      string rowCsv=sPos+","+sSym+","+sDir+","+sEnt+","+sSl+","+sTp+","+sSlp+","
                   +sOpen+","+sClose+","+sPnl+","+sBet;

      // Budget spent, or the endpoint already refused this sweep: keep the row untouched and
      // do NOT replay it (the replay is the expensive part even when no push follows).
      if(done>=1 || pushDead)
        {
         ArrayResize(keep,kept+1); keep[kept]=rowCsv; kept++;
         continue;
        }

      double potPips,potR,reqSl,beSlack,beClearP,beClearR2; int wWin;
      if(PM_Replay(posId,sSym,dir,entry,slPr,tpPr,slPip,openT,closeT,pnl,beT,
                   potPips,potR,reqSl,wWin,beSlack,beClearP,beClearR2))
        {
         // The ORIGINAL stop, not the one we ended up on - the BE rule is the thing being
         // varied, so the simulation must start from the stop you actually set at entry.
         double origSl = entry - dir*slPip*SymbolPipFor(sSym);
         string beSim  = PM_SimBE(sSym,dir,entry,origSl,tpPr,slPip,openT,closeT);
         string beOffR="",beOffMiss="",noBeR="";
         PM_SimOffsets(sSym,dir,entry,origSl,tpPr,slPip,openT,closeT,beOffR,beOffMiss,noBeR);
         string spSeries = PM_SpreadSeries(sSym,openT,closeT);
         done++;
         if(!PM_Push(posId,potPips,potR,reqSl,wWin,beSlack,beClearP,beClearR2,beSim,beOffR,beOffMiss,spSeries,noBeR))
           {
            // The push failed (offline?). Keep it and try again next sweep.
            pushDead=true;
            ArrayResize(keep,kept+1); keep[kept]=rowCsv; kept++;
           }
        }
      else
        {
         ArrayResize(keep,kept+1); keep[kept]=rowCsv; kept++;
        }
     }
   FileClose(h);

   // Rewrite the file with only what is still outstanding.
   FileDelete(PM_FILE);
   if(kept>0)
     {
      int w=FileOpen(PM_FILE,FILE_WRITE|FILE_TXT|FILE_ANSI,',');
      if(w!=INVALID_HANDLE)
        {
         for(int i=0;i<kept;i++) FileWrite(w,keep[i]);
         FileClose(w);
        }
     }
  }


//==================================================================
//  TRADE REPLAY — candle export (Stage 2: two-pass)
//  Pass 1 at close+30m makes the trade replayable inside the session.
//  Pass 2 after the trading day ends extends the M1 window to cover
//  the rest of that day. Mirrors the PM queue/sweep file idiom.
//==================================================================
string CE_FILE    = "MMReplayCandles2.csv";  // v2 queue: 5 cols (adds stage)
string CE_FILE_V1 = "MMReplayCandles.csv";   // legacy 4-col queue, retired on upgrade

int             CE_TF_MIN[6] = {1,5,15,60,240,1440};
ENUM_TIMEFRAMES CE_TF_PER[6] = {PERIOD_M1,PERIOD_M5,PERIOD_M15,PERIOD_H1,PERIOD_H4,PERIOD_D1};
// v8.7: H1/H4/D1 windows shortened - the deep-history backfill below keeps those timeframes full,
// so re-sending a year of H4 and four of D1 with every single trade was wasted time.
long            CE_BACK[6]   = {10*86400, 10*86400, 20*86400, 30*86400,  90*86400,  365*86400}; // secs before entry
long            CE_FWD[6]    = { 6*3600,     86400,    86400,  3*86400,   7*86400,     14*86400}; // secs after exit
int             CE_BATCH     = 3000;      // bars per POST
int             CE_BUDGET_MS = 8000;      // max wall-clock one export may spend per sweep
long            CE_READY     = 30*60;     // PASS 1: replayable this soon after close
long            CE_DAY_M     = 120;       // PASS 2: grace past end-of-day so the last bar has closed

// Fire-and-forget POST to ingest-candles (mirrors SyncPost, longer timeout for big batches).
// v9.19 (29 Oct 2026): per-broker candles - every post says its feed (this MT5's server), and the server's reply sets how fast and
// how far back the deep history goes (one batch a minute and the last 30 days to start with; raised from the server, no new build).
int  g_hbPace=1;    // batches per M1 bar for the deep history (the reply's "pace", 1-4)
long g_hbDays=30;   // how many days back it goes for now (the reply's "days"; 0 = its full depth)
long CpJsonNum(string s,string key,long def){ int i=StringFind(s,"\""+key+"\":"); if(i<0) return def; return StringToInteger(StringSubstr(s,i+StringLen(key)+3,12)); }
bool CandlePost(string json)
  {
   if(StringGetCharacter(json,0)=='{') json="{\"feed\":\""+AccountInfoString(ACCOUNT_SERVER)+"\","+StringSubstr(json,1);   // v9.19
   char post[]; StringToCharArray(json,post,0,StringLen(json),CP_UTF8);
   char result[]; string rh;
   string headers="Content-Type: application/json\r\nAuthorization: Bearer "+SYNC_KEY+"\r\n";
   ResetLastError();
   int code=WebRequest("POST",InpCandlesURL,headers,5000,post,result,rh);   // 5s, not 15: this blocks the ONE event thread
   if(code==-1)
     {
      int err=GetLastError();
      if(err==4060) PrintFormat("Replay candles: '%s' not allowed. Add it under Tools > Options > Expert Advisors > Allow WebRequest.",InpCandlesURL);
      else          PrintFormat("Replay candles: WebRequest failed (error %d).",err);
      return false;
     }
   if(code==200)
     {
      string rs=CharArrayToString(result);
      long pc=CpJsonNum(rs,"pace",-1), dy=CpJsonNum(rs,"days",-1);
      if(pc>=1 && pc<=4) g_hbPace=(int)pc;
      if(dy>=0) g_hbDays=dy;
      return true;
     }
   PrintFormat("Replay candles: server returned HTTP %d (%s)",code,CharArrayToString(result));
   return false;
  }

// Queue a closed trade for candle export. stage 0 = nothing sent yet.
void HB_AddSymbol(string sym);   // Trade Replay deep history, defined below
bool g_ceWorked=false;           // CE_Sweep exported something this bar - deep history waits a bar
uint g_lastTickMs=0;             // v8.71: GetTickCount() of the last tick - tells the timer the market is shut

void CE_Queue(ulong posId,string sym,datetime openT,datetime closeT)
  {
   if(StringLen(g_syncTokenEff)==0) return;
   HB_AddSymbol(sym);
   if(FileIsExist(CE_FILE))    // de-dupe: don't queue the same position twice
     {
      int hr=FileOpen(CE_FILE,FILE_READ|FILE_CSV|FILE_ANSI|FILE_SHARE_READ|FILE_SHARE_WRITE,',');
      if(hr!=INVALID_HANDLE)
        {
         while(!FileIsEnding(hr))
           { string p=FileReadString(hr); if(StringLen(p)==0) break;
             FileReadString(hr); FileReadString(hr); FileReadString(hr); FileReadString(hr);  // sym,open,close,stage
             if(p==(string)posId){ FileClose(hr); return; } }
         FileClose(hr);
        }
     }
   int h=FileOpen(CE_FILE,FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
   if(h==INVALID_HANDLE) return;
   FileSeek(h,0,SEEK_END);
   FileWrite(h,(string)posId,sym,(string)(long)openT,(string)(long)closeT,"0");
   FileClose(h);
  }

// Pull every timeframe's window for one trade and POST it.
//   full=false  PASS 1: forward edge is simply "whatever exists now".
//   full=true   PASS 2: M1 (and any TF whose window is shorter) is extended to the END
//               of the trade's server day. Longer windows are never shortened, so D1
//               keeps its 14 days.
// Returns false on any failure so the caller keeps the trade queued and retries.
bool CE_ExportTrade(string sym,datetime openT,datetime closeT,bool full)
  {
   // WALL-CLOCK BUDGET. One trade's export is ~10 sequential POSTs (6 timeframes, M1 alone
   // batching ~14k bars at 3000 a time), each a BLOCKING WebRequest. At 15s apiece that is a
   // ~150-second freeze of the EA's single event thread inside one OnTick, with nothing logged
   // because a successful post prints nothing. Return false once the budget is spent: the row
   // stays queued and resumes on the next M1 bar.
   // v9.18: it really resumes now - from the batch after the last one that went in (a terminal variable per trade window and pass).
   // It used to start again at the first timeframe: under load no export finished inside the budget, and on 29 Oct 2026 every chart
   // of the demo re-sent the same 10 days of M1 each minute for four hours (the database ran out of disk IO).
   uint _t0=GetTickCount();
   int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS); if(dg<=0) dg=g_digits;
   datetime eod=PM_EndOfDay(closeT);
   string pk="MMC_CEP_"+sym+"_"+IntegerToString((long)openT)+"_"+IntegerToString((long)closeT)+(full?"F":"P");
   int t0i=0, i0=0;
   if(GlobalVariableCheck(pk)){ long pv=(long)GlobalVariableGet(pk); t0i=(int)(pv/1000000); i0=(int)(pv%1000000); if(t0i<0 || t0i>5){ t0i=0; i0=0; } }
   for(int ti=t0i;ti<6;ti++)
     {
      datetime from=(datetime)((long)openT  - CE_BACK[ti]);
      datetime to  =(datetime)((long)closeT + CE_FWD[ti]);
      if(full && to<eod) to=eod;               // extend to the rest of the trading day
      if(to>TimeCurrent()) to=TimeCurrent();   // never ask for bars that do not exist yet
      MqlRates r[];
      int n=CopyRates(sym,CE_TF_PER[ti],from,to,r);
      if(n<=0) continue;                       // broker keeps nothing here — skip this TF
      int i=(ti==t0i) ? i0 : 0;
      while(i<n)
        {
         string bars=""; int cnt=0;
         for(; i<n && cnt<CE_BATCH; i++,cnt++)
           {
            long tu=(long)r[i].time - SrvOffAt(r[i].time);   // v8.7: the offset of the bar's own date
            if(cnt>0) bars+=",";
            bars+=StringFormat("[%I64d,%s,%s,%s,%s,%I64d]",tu,   // v9.00: + tick volume
                     DoubleToString(r[i].open,dg),DoubleToString(r[i].high,dg),
                     DoubleToString(r[i].low,dg), DoubleToString(r[i].close,dg),(long)r[i].tick_volume);
           }
         string js=StringFormat("{\"token\":\"%s\",\"symbol\":\"%s\",\"tf\":%d,\"bars\":[%s]}",
                                 g_syncTokenEff,sym,CE_TF_MIN[ti],bars);
         if(!CandlePost(js)) return false;
         GlobalVariableSet(pk,(double)((long)ti*1000000+i));   // v9.18: this far went in
         if(GetTickCount()-_t0>CE_BUDGET_MS)
           {
            Print("Replay candles: export budget spent, resuming next bar.");
            return false;                      // keeps the row queued; picks up where it left off
           }
        }
     }
   GlobalVariableDel(pk);
   return true;
  }

// Work the queue. At most ONE export per call, to bound the WebRequest burst.
void CE_Sweep()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   if(!RuCloser()) return;   // v9.18: ONE chart per terminal works the queue (every chart did, each exporting the same trade)
   if(!FileIsExist(CE_FILE)) return;
   int h=FileOpen(CE_FILE,FILE_READ|FILE_CSV|FILE_ANSI|FILE_SHARE_READ|FILE_SHARE_WRITE,',');
   if(h==INVALID_HANDLE) return;

   string keep[]; int kept=0; ArrayResize(keep,0);
   int done=0; string seen=",";
   g_ceWorked=false;
   while(!FileIsEnding(h))
     {
      string sPos=FileReadString(h); if(StringLen(sPos)==0) break;
      string sSym  =FileReadString(h);
      string sOpen =FileReadString(h);
      string sClose=FileReadString(h);
      string sStage=FileReadString(h);
      datetime openT =(datetime)StringToInteger(sOpen);
      datetime closeT=(datetime)StringToInteger(sClose);
      int      stage =(int)StringToInteger(sStage);
      if(StringFind(seen,","+sPos+",")>=0) continue;   // v9.18: queued twice (two charts at once): dropped
      seen+=sPos+",";

      bool s1ready=(TimeCurrent() >= (datetime)((long)closeT + CE_READY));
      bool s2ready=(TimeCurrent() >= (datetime)((long)PM_EndOfDay(closeT) + CE_DAY_M));

      int newStage=stage; bool drop=false;
      if(done<1 && s2ready)
        {
         // The day is over: send the complete window and be done. Also the path taken when
         // the EA was offline all day — one export, not a pointless pass 1 first.
         done++;
         if(CE_ExportTrade(sSym,openT,closeT,true)) drop=true;
        }
      else if(done<1 && stage==0 && s1ready)
        {
         done++;
         if(CE_ExportTrade(sSym,openT,closeT,false)) newStage=1;   // replayable now; keep for the top-up
        }

      if(!drop)
        {
         ArrayResize(keep,kept+1);
         keep[kept]=sPos+","+sSym+","+sOpen+","+sClose+","+(string)newStage;
         kept++;
        }
     }
   FileClose(h);

   g_ceWorked=(done>0);
   FileDelete(CE_FILE);
   if(kept>0)
     {
      int w=FileOpen(CE_FILE,FILE_WRITE|FILE_TXT|FILE_ANSI,',');
      if(w!=INVALID_HANDLE){ for(int i=0;i<kept;i++) FileWrite(w,keep[i]); FileClose(w); }
     }
  }

// Backfill: queue candle export for every closed position in the last InpSyncDays,
// even ones already synced before this feature existed. CE_Queue de-dupes, so it is
// safe to call; CE_Sweep then works through them one per M1 bar.
void CE_Catchup()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   datetime from=(datetime)((long)TimeGMT()+BrokerOff()-(long)InpSyncDays*86400);
   datetime to  =(datetime)((long)TimeGMT()+BrokerOff()+3600);
   if(!HistorySelect(from,to)) return;

   // Collect unique closed position ids first — HistorySelectByPosition below would
   // otherwise thrash the history selection mid-loop.
   ulong posIds[]; int np=0;
   int deals=HistoryDealsTotal();
   for(int i=0;i<deals;i++)
     {
      ulong dt=HistoryDealGetTicket(i); if(dt==0) continue;
      long de=(long)HistoryDealGetInteger(dt,DEAL_ENTRY);
      if(de!=DEAL_ENTRY_OUT && de!=DEAL_ENTRY_INOUT && de!=DEAL_ENTRY_OUT_BY) continue;
      ulong pid=(ulong)HistoryDealGetInteger(dt,DEAL_POSITION_ID);
      if(pid==0) continue;
      bool seen=false; for(int k=0;k<np;k++) if(posIds[k]==pid){ seen=true; break; }
      if(!seen){ ArrayResize(posIds,np+1); posIds[np]=pid; np++; }
     }

   for(int j=0;j<np;j++)
     {
      ulong pid=posIds[j];
      if(!HistorySelectByPosition(pid)) continue;
      int n=HistoryDealsTotal(); string sym=""; datetime oT=0,cT=0;
      for(int k=0;k<n;k++)
        {
         ulong d2=HistoryDealGetTicket(k); if(d2==0) continue;
         if(sym=="") sym=HistoryDealGetString(d2,DEAL_SYMBOL);
         long e2=(long)HistoryDealGetInteger(d2,DEAL_ENTRY);
         datetime tt=(datetime)HistoryDealGetInteger(d2,DEAL_TIME);
         if(e2==DEAL_ENTRY_IN){ if(oT==0 || tt<oT) oT=tt; }
         else                 { if(tt>cT) cT=tt; }
        }
      if(sym!="" && oT>0 && cT>0) CE_Queue(pid,sym,oT,cT);
     }
  }

// Run the backfill once per queue version. The v1 file had four columns and cannot be
// parsed by the five-column reader above, so it is retired rather than migrated — the
// backfill re-queues those trades in the new format, and CE_Queue de-dupes.
// To force a re-run, delete "MTM_ce_catchup_v2" in the Global Variables window (F3).
void CE_CatchupOnce()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   string key="MTM_ce_catchup_v2";
   if(GlobalVariableCheck(key)) return;
   if(FileIsExist(CE_FILE_V1)) FileDelete(CE_FILE_V1);
   CE_Catchup();
   GlobalVariableSet(key,1.0);
  }

//==================================================================
//  TRADE REPLAY - DEEP HISTORY  (v8.7)
//  For every symbol you trade, fills each timeframe back to a set depth - D1: everything the
//  broker has - one batch at a time, and only while you have nothing open, so the EA is never
//  held up while it manages a trade. Once a timeframe is full it is topped up hourly.
//  Candles are shared: each symbol is stored once for every Session Terminal member.
//  v8.95 (Nestor, 15 Oct 2026: "can we have more 1m and 5m candles stored? same amount as 15m
//  candles? so they never look empty?"): M1 and M5 go back a year like M15 (they were 3 and 6
//  months, so Practice Replay's 1m / 5m charts had nothing on older days), and M1 is topped up
//  hourly like the rest. A terminal that already finished at the old depth carries on from where
//  it stopped (HB_Load). MT5 only hands over as many bars as Tools > Options > Charts > "Max. bars
//  in chart" allows - a year of M1 is about 375,000, so that needs Unlimited; with less, the
//  Experts tab says "nothing older on this terminal" and M1 stops there. The server keeps the
//  shared store inside its plan: deep M1 / M5 is refused once the database passes its cap.
//  v8.96: a timeframe that stopped short of its depth is looked at again on every start (HB_Load),
//  so raising "Max. bars in chart" and restarting MT5 carries on - before or after M1's turn.
//==================================================================
string HB_REDO      = "MMReplayDeep1.txt";  // v9.21: this terminal has done its one pass below (HB_Load)
string HB_FILE      = "MMReplayHistF.csv";  // sym,tf index,depth,oldest sent,newest sent,done,last top-up (server time)
                                             // v9.19: a new file - the history is sent again, now kept under this MT5's server
long   HB_DEPTH[6]  = {365*86400, 365*86400, 365*86400, 3*365*86400, 5*365*86400, 0};   // M1..D1 before now; 0 = all (M1, M5: a year since 8.95)
int    HB_POSTS_BAR = 2;                    // batches per M1 bar, at most (each is one blocking WebRequest)
string g_hbSym[]; int g_hbSymN=0;
string g_hbS[]; int g_hbT[]; long g_hbDep[]; long g_hbOld[]; long g_hbNew[]; int g_hbDone[]; long g_hbTop[]; int g_hbN=0;
bool   g_hbLoaded=false;
int    g_bdstTries=0;

void HB_AddSymbol(string sym)
  {
   if(StringLen(sym)==0) return;
   for(int i=0;i<g_hbSymN;i++) if(g_hbSym[i]==sym) return;
   ArrayResize(g_hbSym,g_hbSymN+1); g_hbSym[g_hbSymN]=sym; g_hbSymN++;
  }

int HB_Idx(string sym,int ti)
  {
   for(int i=0;i<g_hbN;i++) if(g_hbS[i]==sym && g_hbT[i]==ti) return i;
   int k=g_hbN; g_hbN++;
   ArrayResize(g_hbS,g_hbN); ArrayResize(g_hbT,g_hbN); ArrayResize(g_hbDep,g_hbN); ArrayResize(g_hbOld,g_hbN);
   ArrayResize(g_hbNew,g_hbN); ArrayResize(g_hbDone,g_hbN); ArrayResize(g_hbTop,g_hbN);
   g_hbS[k]=sym; g_hbT[k]=ti; g_hbDep[k]=HB_DEPTH[ti]; g_hbOld[k]=0; g_hbNew[k]=0; g_hbDone[k]=0; g_hbTop[k]=0;
   return k;
  }

void HB_Load()
  {
   if(g_hbLoaded) return;
   g_hbLoaded=true;
   if(!FileIsExist(HB_FILE)){ HB_RedoMark(); return; }   // starts from nothing: it has nothing to send again
   int h=FileOpen(HB_FILE,FILE_READ|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,',');
   if(h==INVALID_HANDLE) return;
   while(!FileIsEnding(h))
     {
      string sym=FileReadString(h); if(StringLen(sym)==0) break;
      int  ti  =(int)StringToInteger(FileReadString(h));
      long dep =StringToInteger(FileReadString(h));
      long old =StringToInteger(FileReadString(h));
      long nw  =StringToInteger(FileReadString(h));
      int  done=(int)StringToInteger(FileReadString(h));
      long top =StringToInteger(FileReadString(h));
      if(ti<0 || ti>5) continue;
      int k=HB_Idx(sym,ti);
      g_hbOld[k]=old; g_hbNew[k]=nw; g_hbDone[k]=done; g_hbTop[k]=top;
      if(dep!=HB_DEPTH[ti]) g_hbDone[k]=0;   // a later build asked for more: carry on from where it stopped
      // 8.96: it stopped SHORT of the depth (MT5's "Max. bars in chart", or the broker's history still arriving) - look
      // again on every start, so raising that setting and restarting MT5 carries on whenever it is done. A terminal that
      // truly has nothing older costs one empty CopyRates per start.
      if(g_hbDone[k] && HB_DEPTH[ti]>0 && old>0 && old > (long)TimeCurrent()-HB_DEPTH[ti]+7*86400) g_hbDone[k]=0;
      g_hbDep[k]=HB_DEPTH[ti];
      HB_AddSymbol(sym);
     }
   FileClose(h);
   // v9.21 (Nestor, 3 Nov 2026: 1-minute and 5-minute Replay further back than 100 days, "yes i do"): while the server's storage limit stood it stored no M1 or
   // M5 older than 100 days and still answered ok, so this terminal counts them as sent. Once, it goes back over them from there; the rest carry on as they were.
   if(!FileIsExist(HB_REDO))
     {
      long edge=(long)TimeCurrent()-99*86400;
      for(int k=0;k<g_hbN;k++) if(g_hbT[k]<=1 && g_hbOld[k]>0 && g_hbOld[k]<edge){ g_hbOld[k]=edge; g_hbDone[k]=0; }
      HB_Save();
      HB_RedoMark();
     }
  }

void HB_RedoMark()
  {
   int h=FileOpen(HB_REDO,FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(h==INVALID_HANDLE) return;
   FileWriteString(h,"1");
   FileClose(h);
  }

void HB_Save()
  {
   int h=FileOpen(HB_FILE,FILE_WRITE|FILE_CSV|FILE_ANSI,',');
   if(h==INVALID_HANDLE) return;
   for(int k=0;k<g_hbN;k++)
      FileWrite(h,g_hbS[k],(string)g_hbT[k],(string)g_hbDep[k],(string)g_hbOld[k],(string)g_hbNew[k],(string)g_hbDone[k],(string)g_hbTop[k]);
   FileClose(h);
  }

// Every symbol traded in the last InpSyncDays, so deep history covers what you actually trade.
void HB_ScanSymbols()
  {
   datetime from=(datetime)((long)TimeCurrent()-(long)InpSyncDays*86400);
   if(!HistorySelect(from,(datetime)((long)TimeCurrent()+3600))) return;
   int n=HistoryDealsTotal();
   for(int i=0;i<n;i++)
     {
      ulong dt=HistoryDealGetTicket(i); if(dt==0) continue;
      long ty=HistoryDealGetInteger(dt,DEAL_TYPE);
      if(ty!=DEAL_TYPE_BUY && ty!=DEAL_TYPE_SELL) continue;   // balance / credit rows carry no symbol
      HB_AddSymbol(HistoryDealGetString(dt,DEAL_SYMBOL));
     }
  }

// Which daylight-saving dates the broker's server clock follows. The FX week opens at 17:00 New York
// every Sunday, so the server time of each week's first bar gives that week's offset. For the right
// rule, (server open - New York open - rule's offset) is the same every week - the constant is 0 for
// forex and e.g. an hour for gold, which opens an hour later, so any symbol with a weekend works.
void BrokerDstDetect()
  {
   if(g_bdst>=0) return;
   if(InpBrokerDst==BDST_NONE){ g_bdst=0; return; }
   if(InpBrokerDst==BDST_US)  { g_bdst=1; return; }
   if(InpBrokerDst==BDST_EU)  { g_bdst=2; return; }
   string gk="MTM_broker_dst";
   if(GlobalVariableCheck(gk)){ g_bdst=(int)GlobalVariableGet(gk); return; }
   long now=BrokerOff();
   for(int c=-1;c<g_hbSymN;c++)
     {
      string sym=(c<0)?_Symbol:g_hbSym[c];
      MqlRates r[];
      int n=CopyRates(sym,PERIOD_H1,(datetime)((long)TimeCurrent()-730*86400),TimeCurrent(),r);
      if(n<500) continue;                          // not loaded yet (or no history): another symbol / next bar
      long res[][3]; int w=0, wSum=0, wWin=0;
      for(int i=1;i<n;i++)
        {
         if((long)r[i].time-(long)r[i-1].time < 36*3600) continue;   // not a weekend gap
         long srvOpen=(long)r[i].time;
         datetime ua=(datetime)(srvOpen-now);
         MqlDateTime d; TimeToStruct(ua,d);
         long day0=(long)ua-(long)(d.hour*3600+d.min*60+d.sec);
         if(d.day_of_week==1) day0-=86400;             // opened just after midnight UTC Monday: that week's Sunday
         else if(d.day_of_week!=0) continue;           // a holiday gap, not a weekend
         long nyOpen=day0+(IsUsDST((datetime)(day0+21*3600))?21:22)*3600;
         ArrayResize(res,w+1);
         for(int rule=0;rule<3;rule++)
           {
            long stdR=now-(BrokerDstOn(rule,TimeGMT())?3600:0);
            res[w][rule]=(srvOpen-nyOpen)-(stdR+(BrokerDstOn(rule,(datetime)nyOpen)?3600:0));
           }
         if(IsUsDST((datetime)nyOpen)) wSum++; else wWin++;
         w++;
        }
      if(w<12 || wSum<3 || wWin<3) continue;           // needs weeks on both sides of a clock change
      int best=0, bestSc=-1;
      for(int rule=0;rule<3;rule++)
        {
         int sc=0;
         for(int a=0;a<w;a++)
           {
            int cnt=0;
            for(int b=0;b<w;b++) if(MathAbs((double)(res[a][rule]-res[b][rule]))<=900.0) cnt++;
            if(cnt>sc) sc=cnt;
           }
         if(sc>bestSc){ bestSc=sc; best=rule; }
        }
      if(bestSc < (int)(w*0.9)) continue;               // no rule fits cleanly on this symbol
      g_bdst=best;
      GlobalVariableSet(gk,(double)best);
      string nm[3]={"does not change for daylight saving","follows US daylight-saving dates","follows EU daylight-saving dates"};
      PrintFormat("Replay history: the broker's server clock %s (GMT%+.1f now; %d of %d weeks on %s agree).",nm[best],(double)now/3600.0,bestSc,w,sym);
      return;
     }
   g_bdstTries++;
   if(g_bdstTries>=60)   // an hour of trying: fall back to today's offset, as before 8.7
     {
      g_bdst=0;
      Print("Replay history: could not tell whether the broker's clock changes for daylight saving - using today's offset for all history. Set 'Broker server clock' in the EA inputs if you know it.");
     }
  }

string HB_TfName(int ti){ string n[6]={"M1","M5","M15","H1","H4","D1"}; return n[ti]; }

void HB_Report(int k)
  {
   string sym=g_hbS[k]; int ti=g_hbT[k];
   string back=(g_hbOld[k]>0)?TimeToString((datetime)g_hbOld[k],TIME_DATE):"-";
   long want=HB_DEPTH[ti];
   bool shortOf=(want>0 && g_hbOld[k]>0 && g_hbOld[k] > (long)TimeCurrent()-want+7*86400);
   PrintFormat("Replay history: %s %s complete, back to %s%s.",sym,HB_TfName(ti),back,shortOf?" (nothing older on this terminal)":"");
   if(shortOf)
     {
      int mb=TerminalInfoInteger(TERMINAL_MAXBARS);
      if(Bars(sym,CE_TF_PER[ti])>=(int)(mb*0.95))
         PrintFormat("Replay history: MT5 keeps at most %d bars per chart. For more, raise Tools > Options > Charts > Max bars in chart (or Unlimited) and restart MT5.",mb);
     }
  }

bool HB_Post(string sym,int ti,MqlRates &r[],int from,int to)
  {
   int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS); if(dg<=0) dg=g_digits;
   string bars=""; int cnt=0;
   for(int i=from;i<to;i++)
     {
      long tu=(long)r[i].time-SrvOffAt(r[i].time);
      if(cnt>0) bars+=",";
      bars+=StringFormat("[%I64d,%s,%s,%s,%s,%I64d]",tu,   // v9.00: + tick volume
               DoubleToString(r[i].open,dg),DoubleToString(r[i].high,dg),
               DoubleToString(r[i].low,dg), DoubleToString(r[i].close,dg),(long)r[i].tick_volume);
      cnt++;
     }
   if(cnt==0) return true;
   return CandlePost(StringFormat("{\"token\":\"%s\",\"symbol\":\"%s\",\"tf\":%d,\"bars\":[%s]}",g_syncTokenEff,sym,CE_TF_MIN[ti],bars));
  }

// One batch further into the past. True if it posted.
bool HB_Back(int k)
  {
   string sym=g_hbS[k]; int ti=g_hbT[k]; ENUM_TIMEFRAMES per=CE_TF_PER[ti];
   long lim=(HB_DEPTH[ti]>0)?((long)TimeCurrent()-HB_DEPTH[ti]):0;
   if(g_hbOld[k]>0 && g_hbOld[k]<=lim){ g_hbDone[k]=1; HB_Report(k); return false; }
   // v9.19: no further back than the server says for now (recent weeks first, then deeper) - waits there, not done
   if(g_hbDays>0 && g_hbOld[k]>0 && g_hbOld[k]<=(long)TimeCurrent()-g_hbDays*86400) return false;
   datetime end=(g_hbOld[k]>0)?(datetime)(g_hbOld[k]-1):TimeCurrent();
   MqlRates r[];
   ResetLastError();
   int n=CopyRates(sym,per,end,CE_BATCH,r);          // up to CE_BATCH bars ending at `end`, oldest first
   bool synced=(SeriesInfoInteger(sym,per,SERIES_SYNCHRONIZED)!=0);
   if(n<=0)
     {
      if(synced){ g_hbDone[k]=1; HB_Report(k); }      // nothing older exists; otherwise still downloading - next bar
      return false;
     }
   int from=0; while(from<n && (long)r[from].time<lim) from++;
   if(from<n && !HB_Post(sym,ti,r,from,n)) return false;   // markers unchanged: the same batch is retried
   if(g_hbNew[k]==0) g_hbNew[k]=(long)r[n-1].time;
   g_hbOld[k]=(long)r[(from<n)?from:(n-1)].time;
   if(from>0 || (n<CE_BATCH && synced)){ g_hbDone[k]=1; HB_Report(k); }
   return (from<n);
  }

// Keep a full timeframe current: what has formed since the last send, hourly. Not M1.
bool HB_Top(int k)
  {
   int ti=g_hbT[k];
   if(g_hbNew[k]==0) return false;                    // M1 included since 8.95: Practice Replay needs it every day
   if((long)TimeCurrent()-g_hbTop[k] < 3600) return false;
   string sym=g_hbS[k];
   MqlRates r[];
   int n=CopyRates(sym,CE_TF_PER[ti],(datetime)g_hbNew[k],TimeCurrent(),r);   // from the last bar sent: it may have been unfinished
   if(n<=0){ g_hbTop[k]=(long)TimeCurrent(); return false; }
   int to=MathMin(n,CE_BATCH);
   if(!HB_Post(sym,ti,r,0,to)) return false;
   g_hbNew[k]=(long)r[to-1].time;
   if(to==n) g_hbTop[k]=(long)TimeCurrent();   // caught up; otherwise the next batch goes on the next bar
   return true;
  }

// Once per M1 bar, after the per-trade export.
void HB_Step(int maxPosts=2)
  {
   if(StringLen(g_syncTokenEff)==0) return;
   // v9.18: ONE chart per terminal (the lowest chart id running this EA, as for the symbols with no chart) sends the history and the
   // top-ups, for every chart's symbol. Every chart used to, each from its own copy of the shared progress file: a terminal with 9
   // charts sent the same history 9 times, and the restarts of 29 Oct 2026 were followed by candle floods that ran the database out of
   // disk IO. A chart that has just become the one (the last one was closed) starts from the progress saved, not its own old copy.
   static bool s_hbMine=false;
   if(!RuCloser()){ s_hbMine=false; return; }
   if(!s_hbMine){ s_hbMine=true; g_hbLoaded=false; }
   // v9.14: the live line first. A year of history going up holds this EA's timer for 20 s or more, and the line's handshake runs on
   // that timer - a chart opened by Live Charts' "chart" command was 26 s from its first live price on the demo (24 Oct 2026). Up to
   // 20 s after the start, the history waits until the line has joined (or is off).
   if(!LwJoined() && !g_lwOff && GetTickCount()-g_eaStartMs<20000) return;
   if(g_bdst<0){ BrokerDstDetect(); if(g_bdst<0) return; }   // old bars go out with the right times, or not at all
   if(g_ceWorked) return;                                    // a closed trade's candles went this bar
   if(PositionsTotal()>0 || OrdersTotal()>0) return;         // never hold the EA up while it manages a trade
   HB_Load();
   { string me=MQLInfoString(MQL_PROGRAM_NAME);
     for(long c=ChartFirst(); c>=0; c=ChartNext(c)) if(ChartGetString(c,CHART_EXPERT_NAME)==me) HB_AddSymbol(ChartSymbol(c)); }   // every chart's symbol
   int posts=0;
   for(int s=0;s<g_hbSymN && posts<maxPosts;s++)
      for(int ti=5;ti>=0 && posts<maxPosts;ti--)        // D1 first: the deepest view, and the cheapest
        {
         int k=HB_Idx(g_hbSym[s],ti);
         // v9.20 (2 Nov 2026): every timeframe is kept current while its history goes deeper, and while it waits at the depth the server set. 9.19 topped up only a
         // finished one, so a feed stopped getting new candles for as long as its backfill lasted, and at the server's 30 days for good. HB_Top sends at most hourly.
         bool hbHeld=(g_hbDone[k]==0 && g_hbDays>0 && g_hbOld[k]>0 && g_hbOld[k]<=(long)TimeCurrent()-g_hbDays*86400);
         if(HB_Top(k) || (g_hbDone[k]==0 && !hbHeld && HB_Back(k))) posts++;
        }
   HB_Save();
  }

// Stamp the just-placed trade's detail onto its position id (read back at close).
void SyncStampEntry(ulong posId)
  {
   string sk="MMD_"+(string)posId+"_";
   // Re-measure the stop from the REAL fill to the REAL stop at the moment this entry
   // deal fills. PlaceTrade already does this for MARKET orders (instant fill); doing it
   // here as well covers PENDING (limit/stop) orders, which fill later — by now the
   // position is live with its true open price and stop, so the spread is always included.
   // Falls back to the nominal g_pendSL if the position/stop can't be read.
   double slStamp=g_pendSL;
   for(int _i=PositionsTotal()-1;_i>=0;_i--)
     {
      ulong _tk=PositionGetTicket(_i);
      if(!PositionSelectByTicket(_tk)) continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=posId) continue;
      double _open=PositionGetDouble(POSITION_PRICE_OPEN);
      double _sl  =PositionGetDouble(POSITION_SL);
      double _pip =SymbolPipFor(PositionGetString(POSITION_SYMBOL));
      if(_sl>0 && _pip>0)
        {
         double _real=MathAbs(_open-_sl)/_pip;
         if(_real>0) slStamp=_real;
        }
      break;
     }
   GlobalVariableSet(sk+"sl",   slStamp);
   GlobalVariableSet(sk+"risk", g_pendRisk);
   GlobalVariableSet(sk+"tpr",  g_pendTPr);
   GlobalVariableSet(sk+"tpp",  g_pendTPp);
   GlobalVariableSet(sk+"du",   (double)DistUnitFor(_Symbol));   // the unit sl/tpp/mfe are in
   GlobalVariableSet(sk+"mfe",  0.0);   // peak grows on each tick while open

   // For the post-mortem replay: the TP PRICE, and the stop price as it stands now.
   // MT5 keeps no history of stop modifications - once the position closes, where you
   // had moved your stop to is gone forever. So we record it live, and keep it current
   // in SyncTrackMFE() below. Without this, "retrace to the stop I'd moved it to" is
   // unanswerable.
   for(int _j=PositionsTotal()-1;_j>=0;_j--)
     {
      ulong _tk=PositionGetTicket(_j);
      if(!PositionSelectByTicket(_tk)) continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=posId) continue;
      GlobalVariableSet(sk+"tpx", ShownTP(_tk,PositionGetDouble(POSITION_TP)));   // v9.16: the aim
      GlobalVariableSet(sk+"lsl", PositionGetDouble(POSITION_SL));   // last known stop
      break;
     }
  }

//----------------------------------------------------------------------------
//  SL / TP MODIFICATION LOG
//
//  MT5 keeps NO history of stop or target modifications. Once a position closes, where you
//  moved your stop to is gone - the same reason _lsl exists at all. So each change is
//  appended here, live, as (time, price), and shipped with the trade at close. Recorded on
//  the tick or not at all: a stop moved from a phone while the terminal is shut is missed,
//  which is the same honest limit the MFE tracker carries.
//
//  Held in GlobalVariables under the position's own MMD_<id>_ prefix so it is cleaned up
//  with the rest of that trade's stamp, and bounded - a trade trailed on every tick must
//  not be able to fill the terminal's variable store.
//----------------------------------------------------------------------------
#define MM_MOVE_MAX 12

void MoveLog(string sk,string tag,double px)
  {
   string ck=sk+tag+"n";
   int n=GlobalVariableCheck(ck)?(int)GlobalVariableGet(ck):0;
   if(n>=MM_MOVE_MAX) return;
   // UTC, like every other timestamp this EA ships. TimeCurrent() is BROKER time, and on a
   // UTC+3 server it stamped a move made at 08:00 as 11:00 — hours after the trade had closed,
   // so the replay (which looks up "the level in force at bar time t") never found a move that
   // had happened yet and the SL pill/line stayed on the original all the way through.
   // BrokerOff() is the same trusted offset open_time/close_time already go through.
   GlobalVariableSet(sk+tag+(string)n+"t",(double)((long)TimeCurrent()-BrokerOff()));
   GlobalVariableSet(sk+tag+(string)n+"p",px);
   GlobalVariableSet(ck,(double)(n+1));
  }

// [[epoch,price],...] for the app, or "" when nothing moved. A price of 0 is a REMOVAL
// (stop or target cleared) and is deliberately kept - "he took the stop off" is a finding.
string MoveJson(string sk,string tag,int dg)
  {
   string ck=sk+tag+"n";
   int n=GlobalVariableCheck(ck)?(int)GlobalVariableGet(ck):0;
   if(n<=0) return "";
   string s="[";
   for(int i=0;i<n;i++)
     {
      if(i>0) s+=",";
      s+=StringFormat("[%I64d,%s]",(long)GlobalVariableGet(sk+tag+(string)i+"t"),
                      DoubleToString(GlobalVariableGet(sk+tag+(string)i+"p"),dg));
     }
   return s+"]";
  }

// Track the furthest price moved in our favour, for every open EA position - and, since v8.4,
// the STOP of every open position, EA-placed or not.
// Only runs while MT5 is running (ticks) - the honest limit we flagged.
void SyncTrackMFE()
  {
   if(StringLen(g_syncTokenEff)==0) return;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      ulong  posId=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      string sk="MMD_"+(string)posId+"_mfe";
      // Stamped by this EA at entry. Everything below the stop log is for those trades only.
      long _mg=PositionGetInteger(POSITION_MAGIC);
      bool ours=((_mg==InpMagic || _mg==InpCopyMagic) && GlobalVariableCheck(sk));   // v8.80: copies are stamped too
      string sym  =PositionGetString(POSITION_SYMBOL);
      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      long   type =PositionGetInteger(POSITION_TYPE);
      double liveSL=PositionGetDouble(POSITION_SL);
      string mk="MMD_"+(string)posId+"_";

      // The first stop seen on the position: the initial stop of a trade whose order carried
      // none (stop added after the fill). The entry deal's own DEAL_SL is preferred at close.
      if(liveSL>0 && !GlobalVariableCheck(mk+"isl")) GlobalVariableSet(mk+"isl",liveSL);

      // Log every SL/TP CHANGE, for the app's Trade Replay and, since v8.4, for the widest stop a
      // trade ever had - on every position, because a stop dragged away from entry after the fill
      // is exactly what an entry stamp cannot see. Seeding prev from the live value means the
      // first tick of a position never logs a phantom move.
      double liveTP=ShownTP((ulong)PositionGetInteger(POSITION_TICKET),PositionGetDouble(POSITION_TP));   // v9.16: the aim is what the record keeps
      double ptM=SymbolInfoDouble(sym,SYMBOL_POINT); if(ptM<=0) ptM=_Point;
      double tolM=ptM*0.5;                       // half a point: ignores float noise, catches any real move
      string pS=mk+"pSL", pT=mk+"pTP";
      double prevSL=GlobalVariableCheck(pS)?GlobalVariableGet(pS):liveSL;
      double prevTP=GlobalVariableCheck(pT)?GlobalVariableGet(pT):liveTP;
      if(MathAbs(liveSL-prevSL)>tolM) MoveLog(mk,"sh",liveSL);
      if(MathAbs(liveTP-prevTP)>tolM) MoveLog(mk,"th",liveTP);
      GlobalVariableSet(pS,liveSL);
      GlobalVariableSet(pT,liveTP);

      if(!ours) continue;
      double pip  =SymbolPipFor(sym);
      double fav  =(type==POSITION_TYPE_BUY) ? SymbolInfoDouble(sym,SYMBOL_BID)-entry
                                             : entry-SymbolInfoDouble(sym,SYMBOL_ASK);
      double favPips=(pip>0)? fav/pip : 0.0;
      if(favPips<0) favPips=0.0;
      double cur=GlobalVariableGet(sk);
      if(favPips>cur) GlobalVariableSet(sk,favPips);

      // ...and keep the stop level current. This is the one thing the post-mortem
      // cannot reconstruct afterwards: MT5 discards it when the position closes. Deliberately
      // separate from the move log above: _lsl must stay a real price for the post-mortem,
      // whereas a stop being REMOVED (0) is a change worth recording.
      string lk="MMD_"+(string)posId+"_lsl";
      if(liveSL>0) GlobalVariableSet(lk,liveSL);

      // The moment the stop first reaches breakeven or better. Two questions hide inside a
      // stopped-out trade and they are NOT the same one:
      //
      //   "was my stop too tight?"        -> measured from ENTRY. About the original stop.
      //   "did I move to BE too early?"   -> measured from HERE. About the BE stop.
      //
      // Measuring the second from entry would blame the BE stop for a dip it was never
      // exposed to - the original stop had already survived that. So we mark the moment the
      // stop moved up, and the replay only counts what happened afterwards.
      string bk="MMD_"+(string)posId+"_bet";
      if(!GlobalVariableCheck(bk) && liveSL>0)
        {
         bool atBE=(type==POSITION_TYPE_BUY) ? (liveSL>=entry) : (liveSL<=entry);
         if(atBE) GlobalVariableSet(bk,(double)(long)TimeCurrent());
        }
     }
  }

//==================================================================
//  TRADE COPIER  (v8.80)
//  One trader, several accounts, one entry (Nestor, 28 Sep 2026). Every account runs its own MT5
//  on the same PC or VPS with this EA on a chart; Role on the panel makes one of them the LEAD and
//  the others FOLLOW. The Lead writes what it has open to a small file in MT5's shared Common folder
//  - at once when anything changes, and once a second regardless - and each Follow account reads it
//  10 times a second and makes its own account match:
//    - a new trade is copied straight away, sized by THIS account's own Risk setting over the same
//      stop distance, so every account risks its own amount: the same R everywhere;
//    - stops and targets are copied as a DISTANCE from each account's own fill, never as a price,
//      so a small price difference between two firms can't change the risk. Break-even, trailing
//      steps and dragged stops on the Lead follow the same way;
//    - a partial close copies as the same share of the position; a close closes;
//    - pending orders are copied as pending orders at the same levels.
//  Safety:
//    - never a "reverse": a copy always trades the Lead's direction (opposite trades across your own
//      accounts is hedging, which prop firms forbid);
//    - a trade the Lead opened over 5 minutes ago, or one price has run from by more than 20% of its
//      stop (the same slip rule the EA's own orders use), is skipped - never chased. So is one whose
//      stop is already at break-even. Closes are always copied;
//    - nothing is closed on a stale or half-written Lead file, and neither side acts until its
//      terminal has been connected for 10 seconds (a reconnect or resync can hide trades for a
//      moment). A close is acted on when the Lead's own history confirms the whole position closed;
//      a trade that merely vanished has to stay gone for a full minute first. A Lead that stops
//      running leaves the copies exactly as they are, their stop and target at the broker;
//    - a copy is only forgotten once this account's history confirms it closed, and a refused request
//      backs off (1s, then 10s, then once a minute) instead of hammering the server;
//    - the Follow account's ON/OFF switch, daily trade limit and Algo Trading gate new copies, and a
//      lot below the broker's minimum that would overrisk is skipped rather than rounded up. The daily
//      limit is per symbol (8.94): a copy is checked against today's entries in ITS symbol and the Max
//      trades of that symbol's chart on this account (this chart's when it has none), so a EURUSD copy
//      never uses up gold's;
//    - one chart per account does the copying (an atomic shared lock), so two charts can't double a
//      trade; a role only takes effect after it has been held for 3 seconds, so clicking through the
//      Role button can't make an account a Lead or a Follow for a moment;
//    - the FTMO total of the linked accounts is checked against FTMO's max allocation ($400,000, or
//      its own figure for the account's currency: GBP280,000 for pounds), and no new copies are made over it.
//  Copies carry InpCopyMagic, so the Follow EA's own break-even, trailing and line tools leave them to
//  the Lead. Needs hedging accounts, which every prop firm's MT5 is. Use ONE chart per Follow account:
//  that chart's Risk setting sizes the copies.
//==================================================================
#define CP_FRESH_SEC   10          // a Lead/Follow file older than this = that EA is not running
#define CP_MAX_AGE_SEC 300         // never copy a trade the Lead opened more than 5 minutes ago
#define CP_GONE_MS     60000       // unconfirmed: missing from the Lead for this long before acting
#define CP_KEEP_CLOSED 120         // seconds the Lead keeps announcing a close it confirmed

void   CopierSlowTick();
string CpRiskText();

CTrade copyTrade;
double g_copyInst=0;               // this chart's id in the one-copier-per-account lock
string g_cpSig="";                 // copier card texts last drawn (rebuild the panel only on a change)
bool   g_copyOverCap=false;        // Lead: linked FTMO accounts add up past the max allocation
ulong  g_roleAtMs=0;               // when the current role was set (it acts only once held 3 s)
ulong  g_connSinceMs=0;            // when this terminal last (re)connected

// ---- Lead ----
ulong  g_seenId[]; ulong g_seenMs[];   // when the Lead first saw each trade (PC clock, ms)
ulong  g_leadIds[];                    // what the Lead has open right now
ulong  g_pcId[];  ulong g_pcMs[];      // gone from the Lead, close not yet confirmed by its history
ulong  g_xId[];   ulong g_xMs[];       // confirmed closed, announced for CP_KEEP_CLOSED seconds
string g_copyLeadSig=""; ulong g_copyLeadAt=0; long g_copySeq=0;

// ---- Follow ----
struct CpItem { bool pos; ulong tk; string sym; int dir; int otype; double vol; double open; double sl; double tp; double age; ulong seen; };
struct CpMap  { long lead; ulong lt; ulong ft; double lv0; double fv0; int st; ulong tryMs; ulong waitMs; ulong goneMs; int fails; };
// CpMap.st: 1 = copying (ft is our position or pending order), 2 = skipped, 3 = our copy closed on its
// own (its stop/target, or by hand - never reopened), 4 = closed because the Lead closed. 2-4 are kept
// for an hour after the Lead trade is gone, so a trade that reappears is never copied twice. 0 = dropped.
CpMap  g_cm[];
long   g_copyLead=0;                   // Lead login being followed
int    g_leadCount=0;                  // live Leads found on this PC
string g_leadLabel=""; long g_leadGmt=0; long g_leadSeq=0; int g_leadCap=0; double g_leadBal=0;
bool   g_ownF=false;                   // this chart holds the account's copying lock
string g_cpStatus=""; bool g_cpStatusWarn=false;   // why new trades are not being copied, if they aren't
string g_cpLast="";   bool g_cpLastWarn=false;     // the last copy, or the last skip
string g_symFrom[], g_symTo[];         // Lead symbol -> this account's symbol, cached
string g_mapFrom[], g_mapTo[];         // InpCopySymbols

//---------------------------------------------------------------- small helpers
string CpLogin(){ return IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)); }
string CpFileL(string login){ return "SessionTool_copy_L_"+login+".txt"; }
string CpFileF(string login){ return "SessionTool_copy_F_"+login+".txt"; }
string CpClean(string v){ StringReplace(v,"|","/"); StringReplace(v,"\r"," "); StringReplace(v,"\n"," "); return v; }
bool   CpHedging(){ return AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING; }
string CpFmtK(double v)
  {
   if(v>=1000000.0) return DoubleToString(v/1000000.0,(MathAbs(v/1000000.0-MathRound(v/1000000.0))<0.05)?0:1)+"M";
   return (v>=1000.0) ? IntegerToString((long)MathRound(v/1000.0))+"K" : DoubleToString(v,0);
  }
string CpDirWord(int dir){ return dir>0 ? "buy" : "sell"; }
bool   CpIsFtmo(string company,string server){ string u=company+" "+server; StringToUpper(u); return StringFind(u,"FTMO")>=0; }
// The account's SIZE - its first deposit, a prop account's starting balance - not today's balance: profit
// and losses don't change what FTMO counts toward its limit (Nestor: "it should be 80K, the extra 1k its profit
// from the 70k account"). Read from the whole history once per account, the earliest deposit; until the history
// has one (still loading) the balance stands in and it looks again a minute later.
double   g_acctSize=0.0;
long     g_acctSizeLogin=0;
datetime g_acctSizeTry=0;
double CpAccountSize()
  {
   long lg=AccountInfoInteger(ACCOUNT_LOGIN);
   if(g_acctSize>0 && g_acctSizeLogin==lg) return g_acctSize;
   if(g_acctSizeLogin==lg && TimeLocal()-g_acctSizeTry<60) return AccountInfoDouble(ACCOUNT_BALANCE);
   g_acctSizeLogin=lg; g_acctSizeTry=TimeLocal(); g_acctSize=0.0;
   if(HistorySelect(0,TimeCurrent()+86400))
     {
      datetime first=0;
      for(int i=HistoryDealsTotal()-1;i>=0;i--)
        {
         ulong d=HistoryDealGetTicket(i);
         if(d==0 || HistoryDealGetInteger(d,DEAL_TYPE)!=DEAL_TYPE_BALANCE) continue;
         double p=HistoryDealGetDouble(d,DEAL_PROFIT);
         datetime t=(datetime)HistoryDealGetInteger(d,DEAL_TIME);
         if(p>0 && (first==0 || t<first)){ first=t; g_acctSize=p; }
        }
     }
   return (g_acctSize>0) ? g_acctSize : AccountInfoDouble(ACCOUNT_BALANCE);
  }
// v9.22 (Nestor, 4 Nov 2026: a 10K account down to 9.5K must still read as 10K): the app takes the account's size from this, so never
// the current balance standing in - history not loaded yet, or a broker not showing the deposit, says 0 and the app waits or asks.
double CpFirstDeposit()
  {
   CpAccountSize();
   return (g_acctSize>0 && g_acctSizeLogin==AccountInfoInteger(ACCOUNT_LOGIN)) ? g_acctSize : 0.0;
  }
// v9.23 (Nestor, 4 Nov 2026: "i want top ups counted for personal accounts"): looked up again only when the balance has moved.
double g_depTotal=0.0, g_depAtBal=-1.0;
double CpDepositsTotal()
  {
   double b=AccountInfoDouble(ACCOUNT_BALANCE);
   if(g_depTotal>0 && MathAbs(b-g_depAtBal)<0.005) return g_depTotal;
   if(!HistorySelect(0,TimeCurrent()+86400)) return g_depTotal;
   double tot=0.0;
   for(int i=HistoryDealsTotal()-1;i>=0;i--)
     {
      ulong d=HistoryDealGetTicket(i);
      if(d==0 || HistoryDealGetInteger(d,DEAL_TYPE)!=DEAL_TYPE_BALANCE) continue;
      double p=HistoryDealGetDouble(d,DEAL_PROFIT);
      if(p>0) tot+=p;
     }
   if(tot>0){ g_depTotal=tot; g_depAtBal=b; }
   return g_depTotal;
  }
// "FTMO 70K": the firm's first word and the account size, rounded to the thousand.
// The firm's short name, for the panel title and the Lead's copier card alike (8.85, Nestor 30 Sep: the title used
// the full company name and, too long for the bar, lost the account size to the "..."): "FTMO" for FTMO, else the
// company's first word - skipping a leading "The" ("The Funded Trader" -> "Funded") - at most 12 letters.
string CpShortFirm(string company)
  {
   string c=company; StringTrimLeft(c); StringTrimRight(c);
   string u=c; StringToUpper(u);
   if(StringFind(u,"FTMO")>=0) return "FTMO";
   if(StringSubstr(u,0,4)=="THE " && StringLen(c)>4){ c=StringSubstr(c,4); StringTrimLeft(c); }
   int sp=StringFind(c," "); if(sp>0) c=StringSubstr(c,0,sp);
   if(StringLen(c)>12) c=StringSubstr(c,0,12);
   return c;
  }
string CpAcctLabel(string company,double bal)
  {
   return CpShortFirm(company)+" "+CpFmtK(bal);
  }
string CopyRoleText(){ return g_copyRole==CR_LEAD ? "LEAD" : (g_copyRole==CR_FOLLOW ? "FOLLOW" : "OFF"); }
color  CopyRoleColor(){ return g_copyRole==CR_LEAD ? COL_PANEL_ACC : (g_copyRole==CR_FOLLOW ? COL_TAB_ON : COL_PANEL_BTX); }

// ---- ACCOUNT NAME: v8.84 on the chart (Nestor, 29 Sep 2026: "write the name of the account on the chart top center");
// v8.85 in the panel's title bar instead of "Minimalist Manager" (Nestor, 30 Sep: "replace the name minimalist manager in
// the panels title with the ftmo 70k . lead"). The firm and the account's size, read from the account itself
// ("FTMO 70K"), plus the copier role while it has one - LEAD green / FOLLOW blue, the colours of the Trade Copier's own
// role button. So every MT5 window says which account it is. Nothing to set. Arial 8, the ON/OFF button's size. The firm
// is its short name (CpShortFirm, as on the Lead's card); should even that not fit, the firm is shortened, never the size.
string AccLblFirm()
  {
   string co=AccountInfoString(ACCOUNT_COMPANY), sv=AccountInfoString(ACCOUNT_SERVER);
   return CpIsFtmo(co,sv) ? "FTMO" : CpShortFirm(CpClean(co));
  }
string AccLblSize(){ double sz=CpAccountSize(); return (sz>0) ? CpFmtK(sz) : ""; }
string AccLblName(){ string z=AccLblSize(); return (z=="") ? AccLblFirm() : AccLblFirm()+" "+z; }
void PanelTitle(int x,int y,int maxW)
  {
   string firm=AccLblFirm(), size=AccLblSize(), name=AccLblName(), dot=ShortToString(0x00B7);
   string role=(g_copyRole==CR_LEAD) ? "LEAD" : (g_copyRole==CR_FOLLOW ? "FOLLOW" : "");
   uint   wN=0,hN=0,wD=0,hD=0,wR=0,hR=0;
   int    gap=_s(5), avail=_s(maxW);
   TextSetFont("Arial",-80);   // the ON/OFF button's size (Nestor: "smaller like the off button font")
   TextGetSize(dot,wD,hD); TextGetSize(role,wR,hR);
   while(true)
     {
      TextGetSize(name,wN,hN);
      int tot=(int)wN+((role=="") ? 0 : 2*gap+(int)wD+(int)wR);
      if(tot<=avail || StringLen(firm)<=3) break;
      firm=StringSubstr(firm,0,StringLen(firm)-1);                    // the firm gives way; the size always shows
      name=firm+ShortToString(0x2026)+((size=="") ? "" : " "+size);
     }
   // y is the MIDDLE of the ON/OFF button (Nestor: "in line with the OFF button" - top-anchored it sat 3 px low):
   // anchored by its own centre, the text lines up with the button's, which MT5 also centres.
   mkLabel(PP+"NAME",x,y,name,COL_PANEL_NAME,8);
   ObjectSetInteger(0,PP+"NAME",OBJPROP_ANCHOR,ANCHOR_LEFT);
   ObjectSetString(0,PP+"NAME",OBJPROP_TOOLTIP,"Minimalist Manager - "+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+" "+AccountInfoString(ACCOUNT_SERVER));
   if(role==""){ ObjectDelete(0,PP+"NDOT"); ObjectDelete(0,PP+"NROLE"); return; }
   int x0=_s(x);
   mkLabel(PP+"NDOT",x,y,dot,COL_PANEL_ICON,8);
   ObjectSetInteger(0,PP+"NDOT",OBJPROP_XDISTANCE,x0+(int)wN+gap);
   ObjectSetInteger(0,PP+"NDOT",OBJPROP_ANCHOR,ANCHOR_LEFT);
   mkLabel(PP+"NROLE",x,y,role,CopyRoleColor(),8);
   ObjectSetInteger(0,PP+"NROLE",OBJPROP_XDISTANCE,x0+(int)wN+gap+(int)wD+gap);
   ObjectSetInteger(0,PP+"NROLE",OBJPROP_ANCHOR,ANCHOR_LEFT);
  }
// Once a second: the title follows the account - the size once it is found in the history, a role switched on another
// chart. And the chart labels 8.84 drew are taken away (a chart that ran it keeps them otherwise).
void AccountLabel(bool force)
  {
   static bool   s_clean=false;
   static string s_key="";
   if(!s_clean)
     {
      s_clean=true;
      ObjectDelete(0,PFX+"ACC_NAME"); ObjectDelete(0,PFX+"ACC_DOT"); ObjectDelete(0,PFX+"ACC_ROLE"); ObjectDelete(0,PFX+"ACC_SUB");
     }
   string key=AccLblName()+"|"+IntegerToString((int)g_copyRole);
   if(key==s_key) return;
   bool first=(s_key=="");
   s_key=key;
   if(!first) BuildPanel();   // redraws the title in place (OnInit has just built the panel, so not the first time)
  }
int    CopierRows(){ return 1+ArraySize(g_cpRowL); }
void   CpRow(string l,string v,color c)
  {
   int n=ArraySize(g_cpRowL); if(n>=CP_ROWS_MAX) return;
   ArrayResize(g_cpRowL,n+1); ArrayResize(g_cpRowV,n+1); ArrayResize(g_cpRowC,n+1);
   g_cpRowL[n]=l; g_cpRowV[n]=v; g_cpRowC[n]=c;
  }
void   CpRowsClear(){ ArrayResize(g_cpRowL,0); ArrayResize(g_cpRowV,0); ArrayResize(g_cpRowC,0); }
void   CpDelAt(ulong &a[],ulong &b[],int i)
  {
   int n=ArraySize(a);
   for(int k=i;k<n-1;k++){ a[k]=a[k+1]; b[k]=b[k+1]; }
   ArrayResize(a,n-1); ArrayResize(b,n-1);
  }
int    CpIdx(ulong &a[],ulong v){ for(int i=0;i<ArraySize(a);i++) if(a[i]==v) return i; return -1; }
void   CpAdd(ulong &a[],ulong &b[],ulong v){ if(CpIdx(a,v)>=0) return; int n=ArraySize(a); ArrayResize(a,n+1); ArrayResize(b,n+1); a[n]=v; b[n]=GetTickCount64(); }
// A price on this symbol's tick grid - a level off the grid is refused, or moved by the server so it
// never matches and would be sent again and again.
double CpNorm(string sym,double px)
  {
   if(px<=0) return 0.0;
   int    dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   double ts=SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_SIZE);
   if(ts>0) px=MathRound(px/ts)*ts;
   return NormalizeDouble(px,dg);
  }
// Acting only on a settled view: connected, and for 10 seconds (positions resync after a reconnect),
// with the role held for 3.
bool CpSettled()
  {
   ulong now=GetTickCount64();
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)){ g_connSinceMs=0; return false; }
   if(g_connSinceMs==0) g_connSinceMs=now;
   return (now-g_connSinceMs>=10000 && now-g_roleAtMs>=3000);
  }

// The one-chart-per-account lock, per role. Claimed atomically (GlobalVariableSetOnCondition), so of
// two charts starting together only one wins. The holder keeps it by refreshing a timestamp; another
// chart may take over only once that has gone 5 seconds stale (the holder was closed or crashed).
string CpOwnKey(string role){ return "MMC_OWN_"+CpLogin()+"_"+role; }
bool CpOwn(string role)
  {
   string k=CpOwnKey(role), kt=k+"_t";
   double now=(double)TimeLocal();
   if(!GlobalVariableCheck(k)) GlobalVariableSet(k,0.0);
   double cur=GlobalVariableGet(k);
   if(cur!=g_copyInst)
     {
      double t=GlobalVariableCheck(kt) ? GlobalVariableGet(kt) : 0.0;
      if(cur!=0.0 && now-t<=5.0) return false;               // another chart on this account has it
      if(!GlobalVariableSetOnCondition(k,g_copyInst,cur)) return false;
     }
   GlobalVariableSet(kt,now);
   return true;
  }
bool CpStillOwner(string role){ string k=CpOwnKey(role); return GlobalVariableCheck(k) && GlobalVariableGet(k)==g_copyInst; }
void CpRelease()
  {
   string roles[2]={"L","F"};
   for(int i=0;i<2;i++)
     {
      string k=CpOwnKey(roles[i]);
      if(GlobalVariableCheck(k) && GlobalVariableGet(k)==g_copyInst) GlobalVariableSet(k,0.0);
     }
  }

//---------------------------------------------------------------- symbols
// A symbol's core name: EURUSD.r, EURUSD+, EURUSDm and #EURUSD are all EURUSD; GOLD is XAUUSD.
string CpCore(string v)
  {
   string u=v; StringToUpper(u);
   string o="";
   for(int i=0;i<StringLen(u);i++)
     {
      ushort ch=StringGetCharacter(u,i);
      bool an=((ch>='A' && ch<='Z') || (ch>='0' && ch<='9'));
      if(!an){ if(StringLen(o)>0) break; continue; }
      o+=ShortToString(ch);
     }
   if(StringFind(o,"GOLD")==0)   return "XAUUSD";
   if(StringFind(o,"SILVER")==0) return "XAGUSD";
   if(StringLen(o)>6 && IsCcyCode(StringSubstr(o,0,3)) && IsCcyCode(StringSubstr(o,3,3))) o=StringSubstr(o,0,6);
   return o;
  }
void CpLoadSymbolMap()
  {
   ArrayResize(g_mapFrom,0); ArrayResize(g_mapTo,0);
   string parts[]; int n=StringSplit(InpCopySymbols,',',parts);
   for(int i=0;i<n;i++)
     {
      string kv[]; if(StringSplit(parts[i],'=',kv)!=2) continue;
      string a=kv[0], b=kv[1];
      StringTrimLeft(a); StringTrimRight(a); StringTrimLeft(b); StringTrimRight(b);
      if(a=="" || b=="") continue;
      int m=ArraySize(g_mapFrom); ArrayResize(g_mapFrom,m+1); ArrayResize(g_mapTo,m+1);
      g_mapFrom[m]=a; g_mapTo[m]=b;
     }
  }
// This account's name for a Lead symbol: your own list first, then the same name, then the same core
// name (shortest tradable match). "" when this account has no such symbol. Cached.
string CpSymbol(string lead)
  {
   for(int i=0;i<ArraySize(g_symFrom);i++) if(g_symFrom[i]==lead) return g_symTo[i];
   string res="", ul=lead, cl=CpCore(lead);
   StringToUpper(ul);
   bool cst=false;
   for(int i=0;i<ArraySize(g_mapFrom) && res=="";i++)
     {
      string f=g_mapFrom[i]; StringToUpper(f);
      if((f==ul || CpCore(g_mapFrom[i])==cl) && SymbolExist(g_mapTo[i],cst)) res=g_mapTo[i];
     }
   if(res=="" && SymbolExist(lead,cst)) res=lead;
   if(res=="")
     {
      int total=SymbolsTotal(false);
      for(int i=0;i<total;i++)
        {
         string nm=SymbolName(i,false);
         if(CpCore(nm)!=cl) continue;
         if(SymbolInfoInteger(nm,SYMBOL_TRADE_MODE)!=SYMBOL_TRADE_MODE_FULL) continue;
         if(res=="" || StringLen(nm)<StringLen(res)) res=nm;
        }
     }
   if(res!="") SymbolSelect(res,true);
   int n=ArraySize(g_symFrom); ArrayResize(g_symFrom,n+1); ArrayResize(g_symTo,n+1);
   g_symFrom[n]=lead; g_symTo[n]=res;
   return res;
  }
// FTMO's maximum capital allocation per trader, in the account's own currency - its FAQ (28 Sep 2026):
// "$400,000 ... Equivalent limits apply for other base currencies: EUR320,000; GBP280,000; CAD 480,000;
// AUD 520,000; CHF 320,000; or CZK 8,000,000". 0 for a currency it sets no figure for.
double CpFtmoCap(string ccy)
  {
   if(ccy=="USD") return 400000.0;
   if(ccy=="EUR") return 320000.0;
   if(ccy=="GBP") return 280000.0;
   if(ccy=="CAD") return 480000.0;
   if(ccy=="AUD") return 520000.0;
   if(ccy=="CHF") return 320000.0;
   if(ccy=="CZK") return 8000000.0;
   return 0.0;
  }
double CpToUSD(double v,string ccy);
// Money from one account currency into another. Between currencies FTMO sets limits for, its own
// equivalence ($100K = GBP70K = EUR80K - the ratio of its limits), which is how it sizes accounts;
// otherwise live FX through the dollar. -1 when it can't be converted.
double CpConvert(double v,string from,string to)
  {
   if(from==to) return v;
   double cf=CpFtmoCap(from), ct=CpFtmoCap(to);
   if(cf>0 && ct>0) return v*ct/cf;
   double usd=CpToUSD(v,from); if(usd<0) return -1.0;
   if(to=="USD") return usd;
   double one=CpToUSD(1.0,to); if(one<=0) return -1.0;
   return usd/one;
  }
// Money in US dollars, from this terminal's own FX quotes. -1 when it can't be converted.
double CpToUSD(double v,string ccy)
  {
   if(ccy=="USD") return v;
   string a=CpSymbol(ccy+"USD");
   if(a!=""){ double b=SymbolInfoDouble(a,SYMBOL_BID); if(b>0) return v*b; }
   string c=CpSymbol("USD"+ccy);
   if(c!=""){ double b=SymbolInfoDouble(c,SYMBOL_BID); if(b>0) return v/b; }
   return -1.0;
  }

//---------------------------------------------------------------- both sides
// Does the history confirm this trade is really finished? A position: its closing volume has reached
// its opening volume (a PARTIAL close is not a close). A pending order: cancelled, expired or rejected
// (a FILLED order becomes a position with the same id, and is judged as that).
bool CpConfirmClosed(ulong id)
  {
   if(id==0) return false;
   if(HistorySelectByPosition(id))
     {
      double vin=0.0, vout=0.0;
      for(int i=HistoryDealsTotal()-1;i>=0;i--)
        {
         ulong d=HistoryDealGetTicket(i);
         if(d==0) continue;
         long   de=HistoryDealGetInteger(d,DEAL_ENTRY);
         double v =HistoryDealGetDouble(d,DEAL_VOLUME);
         if(de==DEAL_ENTRY_IN) vin+=v;
         else if(de==DEAL_ENTRY_OUT || de==DEAL_ENTRY_OUT_BY) vout+=v;
        }
      if(vin>0.0 && vout>=vin-1e-8) return true;
     }
   if(HistoryOrderSelect(id))
     {
      long st=HistoryOrderGetInteger(id,ORDER_STATE);
      if(st==ORDER_STATE_CANCELED || st==ORDER_STATE_EXPIRED || st==ORDER_STATE_REJECTED) return true;
     }
   return false;
  }

//---------------------------------------------------------------- Lead
ulong CpSeen(ulong id)
  {
   int i=CpIdx(g_seenId,id);
   if(i>=0) return g_seenMs[i];
   CpAdd(g_seenId,g_seenMs,id);
   return GetTickCount64();
  }
// The Lead's open trades and pending orders, one line each, plus the closes it has confirmed.
//   P|id|symbol|dir|-1|lots|open|sl|tp|age s|first seen ms        (a position)
//   O|ticket|symbol|dir|order type|lots|price|sl|tp|0|first seen   (a pending order)
//   X|id                                                           (confirmed closed or cancelled)
// sig leaves out what changes every second (age), so the file is rewritten on a real change and
// otherwise once a second. Copies of another Lead are never published, so a chain can't loop.
// v9.21: what a Follow is told about a position only just opened by this EA: while it still has the very prices the market order went out with, the stop and target
// the re-anchor is about to put there, so a copy sizes and stamps on the distance asked for, from its first order. Anything else (a stop moved by hand or already
// re-anchored, a pending order's fill, a position past a few seconds) is told as it is.
void CpRqApply(string sym,int dir,double op,long age,double &sl,double &tp)
  {
   if(age>5 || !GlobalVariableCheck(CpRqKey(sym,"W"))) return;
   if((double)TimeGMT()-GlobalVariableGet(CpRqKey(sym,"W"))>10.0) return;
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT); int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   double slD=GlobalVariableGet(CpRqKey(sym,"D")), tpD=GlobalVariableGet(CpRqKey(sym,"P"));
   if(slD>0 && sl>0 && MathAbs(sl-GlobalVariableGet(CpRqKey(sym,"S")))<=pt*0.6)
     {
      double was=sl; sl=NormalizeDouble(op-dir*slD,dg);
      if(MathAbs(sl-was)>pt*0.5) PrintFormat("COPIER: Lead file: %s stop told as %s (the order's %s, not on the fill yet), open %s",sym,DoubleToString(sl,dg),DoubleToString(was,dg),DoubleToString(op,dg));
     }
   if(tpD>0 && tp>0 && MathAbs(tp-GlobalVariableGet(CpRqKey(sym,"T")))<=pt*0.6) tp=NormalizeDouble(op+dir*tpD,dg);
  }
void CpLeadLines(string &lines[],string &sig)
  {
   ArrayResize(lines,0); sig="";
   ulong ids[]; int nid=0;
   long srvNow=(long)TimeTradeServer();
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(!PositionSelectByTicket(tk)) continue;
      if(PositionGetInteger(POSITION_MAGIC)==InpCopyMagic) continue;
      ulong  id =(ulong)PositionGetInteger(POSITION_IDENTIFIER);
      string sym=PositionGetString(POSITION_SYMBOL);
      int    dg =(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
      int    dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1;
      long   age=srvNow-(long)PositionGetInteger(POSITION_TIME); if(age<0) age=0;
      double pubSL=PositionGetDouble(POSITION_SL), pubTP=PositionGetDouble(POSITION_TP);
      if(PositionGetInteger(POSITION_MAGIC)==InpMagic) CpRqApply(sym,dir,PositionGetDouble(POSITION_PRICE_OPEN),age,pubSL,pubTP);   // v9.21
      string core=StringFormat("P|%I64u|%s|%d|-1|%s|%s|%s|%s",id,sym,dir,
                  DoubleToString(PositionGetDouble(POSITION_VOLUME),2),DoubleToString(PositionGetDouble(POSITION_PRICE_OPEN),dg),
                  DoubleToString(pubSL,dg),DoubleToString(pubTP,dg));
      int n=ArraySize(lines); ArrayResize(lines,n+1);
      lines[n]=core+StringFormat("|%I64d|%I64u",age,CpSeen(id));
      sig+=core+";";
      ArrayResize(ids,nid+1); ids[nid++]=id;
     }
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong tk=OrderGetTicket(i);
      if(!OrderSelect(tk)) continue;
      if(OrderGetInteger(ORDER_MAGIC)==InpCopyMagic) continue;
      long ot=OrderGetInteger(ORDER_TYPE);
      if(ot!=ORDER_TYPE_BUY_LIMIT && ot!=ORDER_TYPE_SELL_LIMIT && ot!=ORDER_TYPE_BUY_STOP && ot!=ORDER_TYPE_SELL_STOP) continue;
      string sym=OrderGetString(ORDER_SYMBOL);
      int    dg =(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
      int    dir=(ot==ORDER_TYPE_BUY_LIMIT || ot==ORDER_TYPE_BUY_STOP) ? 1 : -1;
      string core=StringFormat("O|%I64u|%s|%d|%d|%s|%s|%s|%s",tk,sym,dir,(int)ot,
                  DoubleToString(OrderGetDouble(ORDER_VOLUME_CURRENT),2),DoubleToString(OrderGetDouble(ORDER_PRICE_OPEN),dg),
                  DoubleToString(OrderGetDouble(ORDER_SL),dg),DoubleToString(OrderGetDouble(ORDER_TP),dg));
      int n=ArraySize(lines); ArrayResize(lines,n+1);
      lines[n]=core+StringFormat("|0|%I64u",CpSeen(tk));
      sig+=core+";";
      ArrayResize(ids,nid+1); ids[nid++]=tk;
     }
   // Gone since last time: announce a close only once the history confirms it - a trade that merely
   // vanished for a moment (a reconnect) is never reported closed. Each is re-checked for 10 seconds.
   for(int i=0;i<ArraySize(g_leadIds);i++)
     {
      bool still=false;
      for(int j=0;j<nid;j++) if(ids[j]==g_leadIds[i]){ still=true; break; }
      if(!still) CpAdd(g_pcId,g_pcMs,g_leadIds[i]);
     }
   ArrayResize(g_leadIds,nid);
   for(int j=0;j<nid;j++) g_leadIds[j]=ids[j];
   ulong nowMs=GetTickCount64();
   for(int i=ArraySize(g_pcId)-1;i>=0;i--)
     {
      bool back=false;
      for(int j=0;j<nid;j++) if(ids[j]==g_pcId[i]){ back=true; break; }
      bool conf=(!back && CpConfirmClosed(g_pcId[i]));
      if(conf) CpAdd(g_xId,g_xMs,g_pcId[i]);
      if(back || conf || nowMs-g_pcMs[i]>10000) CpDelAt(g_pcId,g_pcMs,i);
     }
   for(int i=ArraySize(g_xId)-1;i>=0;i--)
      if(nowMs-g_xMs[i]>(ulong)CP_KEEP_CLOSED*1000) CpDelAt(g_xId,g_xMs,i);
   for(int i=0;i<ArraySize(g_xId);i++)
     {
      int n=ArraySize(lines); ArrayResize(lines,n+1);
      lines[n]=StringFormat("X|%I64u",g_xId[i]);
      sig+=lines[n]+";";
     }
   for(int i=ArraySize(g_seenId)-1;i>=0;i--)
     {
      bool here=false;
      for(int j=0;j<nid;j++) if(ids[j]==g_seenId[i]){ here=true; break; }
      if(!here) CpDelAt(g_seenId,g_seenMs,i);
     }
  }
// Header, body, and an end line repeating the header's sequence number and the line count, so a
// reader that catches the file mid-write can tell and simply reads it again.
void CpLeadWrite(string &lines[])
  {
   string login=CpLogin();
   int h=FileOpen(CpFileL(login),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return;
   long seq=(long)GetTickCount64(); if(seq<=g_copySeq) seq=g_copySeq+1; g_copySeq=seq;
   int n=ArraySize(lines);
   FileWriteString(h,StringFormat("H|1|%s|%s|%s|%s|%s|%I64d|%I64d|%d|%s\r\n",login,
                   CpClean(AccountInfoString(ACCOUNT_COMPANY)),CpClean(AccountInfoString(ACCOUNT_SERVER)),AccountInfoString(ACCOUNT_CURRENCY),
                   DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),(long)TimeGMT(),seq,g_copyOverCap?1:0,
                   DoubleToString(CpAccountSize(),2)));
   for(int i=0;i<n;i++) FileWriteString(h,lines[i]+"\r\n");
   FileWriteString(h,StringFormat("E|%I64d|%d\r\n",seq,n));
   FileClose(h);
  }
// The Lead writes only from a settled, connected terminal. Disconnected or just reconnected, it stays
// silent: its file goes stale and every Follow account simply holds still.
void CopyLeadTick()
  {
   if(InpCopyMagic==InpMagic || !CpHedging() || !CpSettled()) return;
   string lines[]; string sig;
   CpLeadLines(lines,sig);
   if(!CpOwn("L")) return;
   ulong now=GetTickCount64();
   if(sig==g_copyLeadSig && now-g_copyLeadAt<1000) return;
   g_copyLeadSig=sig; g_copyLeadAt=now;
   CpLeadWrite(lines);
  }

//---------------------------------------------------------------- Follow: reading the Lead
// A Lead file into its header fields, trades and confirmed closes. False unless the file is complete.
// Header: [2] login [3] company [4] server [5] currency [6] balance [7] GMT written [8] sequence [9] over cap
// [10] account size (8.81+; older files end at [9])
bool CpReadLead(string file,string &hdr[],CpItem &items[],ulong &closed[])
  {
   ArrayResize(hdr,0); ArrayResize(items,0); ArrayResize(closed,0);
   int h=FileOpen(file,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return false;
   bool ok=false; int body=0; string seq="";
   while(!FileIsEnding(h))
     {
      string ln=FileReadString(h);
      if(ln=="") continue;
      string f[]; int nf=StringSplit(ln,'|',f);
      if(nf<1) continue;
      if(f[0]=="H"){ if(nf>=10){ ArrayCopy(hdr,f); seq=f[8]; } continue; }
      if(f[0]=="E"){ ok=(nf>=3 && seq!="" && f[1]==seq && (int)StringToInteger(f[2])==body); break; }
      body++;
      if(f[0]=="X" && nf>=2){ int n=ArraySize(closed); ArrayResize(closed,n+1); closed[n]=(ulong)StringToInteger(f[1]); continue; }
      if((f[0]=="P" || f[0]=="O") && nf>=11)
        {
         int n=ArraySize(items); ArrayResize(items,n+1);
         items[n].pos  =(f[0]=="P");
         items[n].tk   =(ulong)StringToInteger(f[1]);
         items[n].sym  =f[2];
         items[n].dir  =(int)StringToInteger(f[3]);
         items[n].otype=(int)StringToInteger(f[4]);
         items[n].vol  =StringToDouble(f[5]);
         items[n].open =StringToDouble(f[6]);
         items[n].sl   =StringToDouble(f[7]);
         items[n].tp   =StringToDouble(f[8]);
         items[n].age  =StringToDouble(f[9]);
         items[n].seen =(ulong)StringToInteger(f[10]);
        }
     }
   FileClose(h);
   return ok && ArraySize(hdr)>=10;
  }
// Which Lead to follow: the one live Lead on this PC, or the login in Inputs. With none (or two and
// no choice made) it keeps the one it had, so that Lead's closes still reach its copies.
void CpPickLead()
  {
   string fname, me=CpLogin();
   long found=0; int nfresh=0;
   long hf=FileFindFirst("SessionTool_copy_L_*.txt",fname,FILE_COMMON);
   if(hf!=INVALID_HANDLE)
     {
      do
        {
         string hdr[]; CpItem it[]; ulong cl[];
         if(!CpReadLead(fname,hdr,it,cl)) continue;
         if(hdr[2]==me) continue;
         if((long)TimeGMT()-StringToInteger(hdr[7])>CP_FRESH_SEC) continue;
         long lg=StringToInteger(hdr[2]);
         if(InpCopyFrom>0 && lg!=InpCopyFrom) continue;
         nfresh++; found=lg;
        }
      while(FileFindNext(hf,fname));
      FileFindClose(hf);
     }
   g_leadCount=nfresh;
   if(nfresh==1) g_copyLead=found;
   else if(InpCopyFrom>0) g_copyLead=InpCopyFrom;
  }

//---------------------------------------------------------------- Follow: the copies
string CpKey(long lead,ulong lt){ return "MMC_"+IntegerToString(lead)+"_"+IntegerToString((long)lt)+"_"; }
void CpSaveMap(int m)
  {
   string k=CpKey(g_cm[m].lead,g_cm[m].lt);
   GlobalVariableSet(k+"ft",(double)g_cm[m].ft);
   GlobalVariableSet(k+"lv",g_cm[m].lv0);
   GlobalVariableSet(k+"fv",g_cm[m].fv0);
   GlobalVariableSet(k+"st",(double)g_cm[m].st);
  }
void CpInitRuntime(int m){ g_cm[m].tryMs=0; g_cm[m].waitMs=1000; g_cm[m].goneMs=0; g_cm[m].fails=0; }
// The copies are kept in terminal global variables, so a restart - or another chart on this account
// taking over - carries on following them instead of opening them again.
void CpLoadMaps()
  {
   ArrayResize(g_cm,0);
   for(int i=0;i<GlobalVariablesTotal();i++)
     {
      string nm=GlobalVariableName(i);
      if(StringFind(nm,"MMC_")!=0) continue;
      string parts[];
      if(StringSplit(nm,'_',parts)!=4 || parts[3]!="st") continue;
      long lead=StringToInteger(parts[1]); ulong lt=(ulong)StringToInteger(parts[2]);
      if(lead<=0 || lt==0) continue;
      string k=CpKey(lead,lt);
      int m=ArraySize(g_cm); ArrayResize(g_cm,m+1);
      g_cm[m].lead=lead; g_cm[m].lt=lt;
      g_cm[m].ft =(ulong)(GlobalVariableCheck(k+"ft") ? GlobalVariableGet(k+"ft") : 0.0);
      g_cm[m].lv0=GlobalVariableCheck(k+"lv") ? GlobalVariableGet(k+"lv") : 0.0;
      g_cm[m].fv0=GlobalVariableCheck(k+"fv") ? GlobalVariableGet(k+"fv") : 0.0;
      g_cm[m].st =(int)GlobalVariableGet(nm);
      CpInitRuntime(m);
     }
  }
int CpFindMap(long lead,ulong lt)
  {
   for(int i=0;i<ArraySize(g_cm);i++) if(g_cm[i].st>0 && g_cm[i].lead==lead && g_cm[i].lt==lt) return i;
   return -1;
  }
// Claim a Lead trade BEFORE sending anything, in the shared variables, so no other chart can copy it.
int CpReserve(ulong lt)
  {
   int m=ArraySize(g_cm); ArrayResize(g_cm,m+1);
   g_cm[m].lead=g_copyLead; g_cm[m].lt=lt; g_cm[m].ft=0; g_cm[m].lv0=0; g_cm[m].fv0=0; g_cm[m].st=1;
   CpInitRuntime(m); g_cm[m].tryMs=GetTickCount64();
   CpSaveMap(m); GlobalVariablesFlush();
   return m;
  }
// v9.19 (Nestor's OneFunded, 30 Oct 2026, 08:13:52: MT5's journal said "failed market buy 1.11 EURUSD ... [AutoTrading disabled by server]",
// this EA printed it on a server nobody reads, and the app said nothing): a Lead trade this Follow did not take is told to the app at once,
// with the broker's retcode and words, once per Lead trade. The copier itself does what it always did. CpReportOk takes it back when a
// copy turns out to be there after all, or a trade that was waiting (Algo Trading off, say) got copied.
string g_cpRpSym=""; int g_cpRpDir=0; double g_cpRpLots=0.0; uint g_cpRpRc=0;   // the trade being worked, for the report
void CpRpSet(string sym,int dir,double lots,uint rc){ g_cpRpSym=sym; g_cpRpDir=dir; g_cpRpLots=lots; g_cpRpRc=rc; }
string CpRpKey(ulong lt){ return "MMC_RPT_"+CpLogin()+"_"+IntegerToString((long)lt); }
void CpReport(ulong lt,string kind,string why)
  {
   string k=CpRpKey(lt);
   if(GlobalVariableCheck(k)) return;
   GlobalVariableSet(k,(double)TimeGMT());
   LiveEnqueue(StringFormat("{\"event\":\"copy_fail\",\"token\":\"%s\",\"login\":\"%s\",\"ticket\":\"%I64u\",\"lead\":\"%I64d\",\"symbol\":\"%s\",\"direction\":\"%s\",\"lots\":%s,\"retcode\":%d,\"kind\":\"%s\",\"why\":\"%s\"}",
               g_syncTokenEff,CpLogin(),lt,g_copyLead,JsonSafe(g_cpRpSym),(g_cpRpDir>0)?"long":"short",DoubleToString(g_cpRpLots,2),(int)g_cpRpRc,kind,JsonSafe(why)));
   PrintFormat("COPIER: told the app lead #%I64u was not copied (%s, retcode %d): %s",lt,kind,(int)g_cpRpRc,why);
  }
void CpReportOk(ulong lt)
  {
   string k=CpRpKey(lt);
   if(!GlobalVariableCheck(k)) return;
   GlobalVariableDel(k);
   LiveEnqueue(StringFormat("{\"event\":\"copy_fail\",\"token\":\"%s\",\"login\":\"%s\",\"ticket\":\"%I64u\",\"ok\":true}",g_syncTokenEff,CpLogin(),lt));
  }
void CpSkipMap(int m,string why)
  {
   g_cm[m].st=2; CpSaveMap(m);
   g_cpLast=why; g_cpLastWarn=true;
   PrintFormat("COPIER: lead #%I64u not copied - %s",g_cm[m].lt,why);
   CpReport(g_cm[m].lt,(g_cpRpRc>0)?"refused":"skip",why);   // v9.19
  }
void CpSkip(ulong lt,string why){ int m=CpReserve(lt); CpSkipMap(m,why); }
void CpForget(int m)
  {
   string k=CpKey(g_cm[m].lead,g_cm[m].lt);
   GlobalVariableDel(k+"ft"); GlobalVariableDel(k+"lv"); GlobalVariableDel(k+"fv"); GlobalVariableDel(k+"st");
   g_cm[m].st=0;
  }
void CpCompact()
  {
   int j=0;
   for(int i=0;i<ArraySize(g_cm);i++){ if(g_cm[i].st==0) continue; if(j!=i) g_cm[j]=g_cm[i]; j++; }
   ArrayResize(g_cm,j);
  }
// Pacing per copy: after any request, wait before the next; after refusals, wait longer - 1s, then 10s
// from the 3rd, then a minute from the 10th - so nothing ever hammers the server (prop firms limit
// requests). Closes keep trying at that pace; everything else too, and the card says so.
bool CpReady(int m){ return GetTickCount64()-g_cm[m].tryMs>=g_cm[m].waitMs; }
void CpTouch(int m){ g_cm[m].tryMs=GetTickCount64(); }
void CpOk(int m){ g_cm[m].fails=0; g_cm[m].waitMs=1000; }
void CpFail(int m,string what)
  {
   g_cm[m].fails++;
   g_cm[m].waitMs=(g_cm[m].fails<3) ? 1000 : ((g_cm[m].fails<10) ? 10000 : 60000);
   if(g_cm[m].fails==1 || g_cm[m].fails%10==0)
      PrintFormat("COPIER: %s on the copy of lead #%I64u refused (%d %s) - trying again.",what,g_cm[m].lt,
                  (int)copyTrade.ResultRetcode(),copyTrade.ResultRetcodeDescription());
   if(g_cm[m].fails==3){ g_cpLast=what+" refused - retrying"; g_cpLastWarn=true; }
  }
// v9.20 (Nestor, 2 Nov 2026: the Lead closes, the broker refuses the copy's close, the copy stays open and nobody is told): told to the app at once
// with the broker's reason, once; the copier keeps retrying as it always did, and CpReportOk clears it when the copy is gone. An answer that may be
// gone on the next try (a requote, no price) waits for the 3rd refusal, about 2 s; "already closed" is no refusal.
void CpReportClose(int m,string kind,string sym,int dir,double vol)
  {
   uint rc=copyTrade.ResultRetcode();
   if(rc==TRADE_RETCODE_POSITION_CLOSED) return;
   bool soft=(rc==TRADE_RETCODE_REQUOTE || rc==TRADE_RETCODE_REJECT || rc==TRADE_RETCODE_TIMEOUT || rc==TRADE_RETCODE_PRICE_CHANGED || rc==TRADE_RETCODE_PRICE_OFF
              || rc==TRADE_RETCODE_TOO_MANY_REQUESTS || rc==TRADE_RETCODE_FROZEN || rc==TRADE_RETCODE_CONNECTION);
   if(soft && g_cm[m].fails<3) return;
   CpRpSet(sym,dir,vol,(rc>0)?rc:1);
   CpReport(g_cm[m].lt,kind,sym+" "+kind+" refused - "+copyTrade.ResultRetcodeDescription());
  }
void CpTradeFor(string sym){ copyTrade.SetTypeFillingBySymbol(sym); }
int  CpFindItem(CpItem &items[],ulong tk){ for(int i=0;i<ArraySize(items);i++) if(items[i].tk==tk) return i; return -1; }
bool CpFindPos(ulong id,ulong &tk,string &sym,int &dir,double &vol,double &op,double &sl,double &tp)
  {
   if(id==0) return false;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong t=PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=id) continue;
      tk=t; sym=PositionGetString(POSITION_SYMBOL);
      dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1;
      vol=PositionGetDouble(POSITION_VOLUME); op=PositionGetDouble(POSITION_PRICE_OPEN);
      sl=PositionGetDouble(POSITION_SL); tp=PositionGetDouble(POSITION_TP);
      return true;
     }
   return false;
  }
// A copy this account holds for a Lead trade, found by its comment - for a send that timed out but
// went through anyway. Returns its position id or order ticket, 0 if there is none.
ulong CpAdopt(ulong lt,double &vol)
  {
   string cm="STC "+IntegerToString((long)lt);
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong t=PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpCopyMagic || PositionGetString(POSITION_COMMENT)!=cm) continue;
      vol=PositionGetDouble(POSITION_VOLUME);
      return (ulong)PositionGetInteger(POSITION_IDENTIFIER);
     }
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong t=OrderGetTicket(i);
      if(!OrderSelect(t)) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=InpCopyMagic || OrderGetString(ORDER_COMMENT)!=cm) continue;
      vol=OrderGetDouble(ORDER_VOLUME_CURRENT);
      return t;
     }
   return 0;
  }
// Lots for a copy: THIS account's Risk setting over the stop distance, so each account risks its own
// amount (Nestor: the 70K at £500, the 10K at £70). Rounded DOWN to the lot step, never above the risk:
// if even the broker's minimum lot would risk more than 1.2x the setting, the copy is skipped. With no
// stop to size from, the same share of the account as the Lead's trade.
double CopyLots(string sym,int dir,double entry,double slPx,double leadLots,double leadBal,double &riskMoney)
  {
   riskMoney=0.0;
   double step=SymbolInfoDouble(sym,SYMBOL_VOLUME_STEP), vmin=SymbolInfoDouble(sym,SYMBOL_VOLUME_MIN), vmax=SymbolInfoDouble(sym,SYMBOL_VOLUME_MAX);
   if(step<=0) return 0.0;
   double lots=0.0;
   if(g_riskMode==RISK_FIXED_LOT) lots=g_fixedLot;
   else if(slPx>0)
     {
      double want=(g_riskMode==RISK_PERCENT) ? CurrentBalance()*g_riskPercent/100.0 : g_riskAmount;
      double perLot=RiskAtStop(sym,dir,1.0,entry,slPx);
      if(perLot>0){ lots=want/perLot; riskMoney=want; }
     }
   if(lots<=0 && leadLots>0 && leadBal>0) lots=leadLots*CurrentBalance()/leadBal;
   if(lots<=0) return 0.0;
   lots=MathFloor(lots/step+1e-9)*step;
   if(lots<vmin)
     {
      if(riskMoney>0 && RiskAtStop(sym,dir,vmin,entry,slPx)>riskMoney*1.2) return 0.0;
      lots=vmin;
     }
   if(lots>vmax) lots=vmax;
   return NormalizeDouble(lots,VolumeDigits(step));
  }
// Is the price here still fair for a Lead position? Never worse than the Lead's entry by more than 20%
// of its stop (or the spread, if that is more) - the same slip rule the EA's own market orders use.
bool CpFair(string fsym,const CpItem &it,double &px,string &why)
  {
   double ask=SymbolInfoDouble(fsym,SYMBOL_ASK), bid=SymbolInfoDouble(fsym,SYMBOL_BID);
   if(ask<=0 || bid<=0){ why=fsym+" has no price"; return false; }
   px=(it.dir>0) ? ask : bid;
   if(MathAbs(px-it.open)>it.open*0.01){ why=fsym+" price differs from the Lead's"; return false; }
   double slDist=(it.sl>0) ? MathAbs(it.open-it.sl) : 0.0;
   double spread=ask-bid, pip=SymbolPipFor(fsym);
   double tol=(slDist>0) ? MathMax(slDist*SLIP_PCT_OF_SL/100.0,spread) : MathMax(spread*2.0,pip);
   double adverse=(it.dir>0) ? px-it.open : it.open-px;
   if(adverse>tol){ why=StringFormat("%s skipped - price moved %.1f %s",fsym,(pip>0)?adverse/pip:0.0,DistUnitKey(fsym)); return false; }
   return true;
  }
// The Lead has a stop, but it sits at (or past) break-even: there is no risk distance to size from or
// to place at our fill, so the copy is skipped rather than opened without a real stop.
bool CpStopAtBE(string fsym,const CpItem &it)
  {
   if(it.sl<=0) return false;
   double loss=(it.dir>0) ? it.open-it.sl : it.sl-it.open;
   return loss<SymbolPipFor(fsym)*0.5;
  }
// Session Terminal detail for a copy - the same stamp the EA leaves on its own trades: stop distance and
// money at risk (the Lead's stop, at our fill), target in pips and R, the unit. Once, at first sight.
void CpStampCopy(ulong posId,string sym,int dir,double op,double sl,double tp,double lots)
  {
   string sk="MMD_"+(string)posId+"_";
   if(GlobalVariableCheck(sk+"risk")) return;
   double pip=SymbolPipFor(sym);
   double slp=(sl>0 && pip>0) ? MathAbs(op-sl)/pip : 0.0;
   double tpp=(tp>0 && pip>0) ? MathAbs(tp-op)/pip : 0.0;
   GlobalVariableSet(sk+"sl",  slp);
   GlobalVariableSet(sk+"risk",RiskAtStop(sym,dir,lots,op,sl));
   GlobalVariableSet(sk+"tpr", (slp>0) ? tpp/slp : 0.0);
   GlobalVariableSet(sk+"tpp", tpp);
   GlobalVariableSet(sk+"du",  (double)DistUnitFor(sym));
   GlobalVariableSet(sk+"mfe", 0.0);
   GlobalVariableSet(sk+"tpx", tp);
   GlobalVariableSet(sk+"lsl", sl);
  }
// A send that failed may still have gone through (a timeout): adopt the copy if it is there, otherwise
// the trade is skipped.
bool CpAdoptOrSkip(int m,ulong lt,double leadVol,string why)
  {
   double av=0.0;
   ulong at=CpAdopt(lt,av);
   if(at>0)
     {
      g_cm[m].ft=at; g_cm[m].lv0=leadVol; g_cm[m].fv0=av; g_cm[m].st=1; CpSaveMap(m);
      PrintFormat("COPIER: the send for lead #%I64u reported '%s' but the copy #%I64u is there - following it.",lt,why,at);
      CpReportOk(lt);   // v9.19
      return true;
     }
   CpSkipMap(m,why);
   return false;
  }
// A Lead position copied at market. m<0: a new copy (claimed here). m>=0: the Lead's pending order
// filled before ours, which was just cancelled - its copy is taken at market instead.
bool CpOpenMarket(int m,const CpItem &it,string fsym)
  {
   if(!CpStillOwner("F")) return false;
   CpRpSet(fsym,it.dir,0.0,0);   // v9.19
   if(CpStopAtBE(fsym,it)){ if(m<0) CpSkip(it.tk,fsym+" skipped - Lead stop at break-even"); else CpSkipMap(m,fsym+" skipped - Lead stop at break-even"); return false; }
   double px=0.0; string why="";
   if(!CpFair(fsym,it,px,why)){ if(m<0) CpSkip(it.tk,why); return false; }
   double slDist=(it.sl>0) ? MathAbs(it.open-it.sl) : 0.0;
   double sl=(slDist>0) ? CpNorm(fsym,px-it.dir*slDist) : 0.0;
   double tp=(it.tp>0) ? CpNorm(fsym,px+(it.tp-it.open)) : 0.0;
   double risk=0.0;
   double lots=CopyLots(fsym,it.dir,px,sl,it.vol,g_leadBal,risk);
   if(lots<=0){ string w=fsym+" skipped - lot too small for this risk"; if(m<0) CpSkip(it.tk,w); else CpSkipMap(m,w); return false; }
   if(m<0) m=CpReserve(it.tk);
   CpTouch(m);
   CpTradeFor(fsym);
   double pt=SymbolInfoDouble(fsym,SYMBOL_POINT);
   double spread=SymbolInfoDouble(fsym,SYMBOL_ASK)-SymbolInfoDouble(fsym,SYMBOL_BID);
   double tolPx=(slDist>0) ? MathMax(slDist*SLIP_PCT_OF_SL/100.0,spread) : MathMax(spread,SymbolPipFor(fsym));
   if(pt>0) copyTrade.SetDeviationInPoints((ulong)MathMax(1.0,MathRound(tolPx/pt)));
   string cm="STC "+IntegerToString((long)it.tk);
   bool ok=(it.dir>0) ? copyTrade.Buy(lots,fsym,0,sl,tp,cm) : copyTrade.Sell(lots,fsym,0,sl,tp,cm);
   uint rc=copyTrade.ResultRetcode();
   if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_DONE_PARTIAL && rc!=TRADE_RETCODE_PLACED))
     { CpRpSet(fsym,it.dir,lots,(rc>0)?rc:1); return CpAdoptOrSkip(m,it.tk,it.vol,fsym+" refused - "+copyTrade.ResultRetcodeDescription()); }   // v9.19: with the broker's retcode
   g_cm[m].ft=copyTrade.ResultOrder(); g_cm[m].lv0=it.vol; g_cm[m].fv0=lots; g_cm[m].st=1;
   CpSaveMap(m);
   CpReportOk(it.tk);   // v9.19: if it had been waiting, it isn't any more
   long lat=(it.seen>0) ? (long)(GetTickCount64()-it.seen) : -1;
   g_cpLast=StringFormat("%s %s %s lots",fsym,CpDirWord(it.dir),DoubleToString(lots,2))
           +((lat>=0 && lat<60000) ? " · "+DoubleToString(lat/1000.0,1)+"s" : "");
   g_cpLastWarn=false;
   PrintFormat("COPIER: copied lead #%I64u -> %s %s %s lots (risk %s) as #%I64u",it.tk,fsym,CpDirWord(it.dir),
               DoubleToString(lots,2),DoubleToString(risk,2),g_cm[m].ft);
   return true;
  }
// A Lead pending order copied as a pending order at the same levels.
void CpOpenPending(const CpItem &it,string fsym)
  {
   if(!CpStillOwner("F")) return;
   CpRpSet(fsym,it.dir,0.0,0);   // v9.19
   if(CpStopAtBE(fsym,it)){ CpSkip(it.tk,fsym+" skipped - Lead stop at entry"); return; }
   double price=CpNorm(fsym,it.open);
   double sl=(it.sl>0) ? CpNorm(fsym,it.sl) : 0.0;
   double tp=(it.tp>0) ? CpNorm(fsym,it.tp) : 0.0;
   double risk=0.0;
   double lots=CopyLots(fsym,it.dir,price,sl,it.vol,g_leadBal,risk);
   if(lots<=0){ CpSkip(it.tk,fsym+" skipped - lot too small for this risk"); return; }
   int m=CpReserve(it.tk);
   CpTradeFor(fsym);
   string cm="STC "+IntegerToString((long)it.tk);
   bool ok=copyTrade.OrderOpen(fsym,(ENUM_ORDER_TYPE)it.otype,lots,0.0,price,sl,tp,ORDER_TIME_GTC,0,cm);
   uint rc=copyTrade.ResultRetcode();
   if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_PLACED))
     { CpRpSet(fsym,it.dir,lots,(rc>0)?rc:1); CpAdoptOrSkip(m,it.tk,it.vol,fsym+" order refused - "+copyTrade.ResultRetcodeDescription()); return; }
   g_cm[m].ft=copyTrade.ResultOrder(); g_cm[m].lv0=it.vol; g_cm[m].fv0=lots;
   CpSaveMap(m);
   CpReportOk(it.tk);   // v9.19
   bool lim=(it.otype==ORDER_TYPE_BUY_LIMIT || it.otype==ORDER_TYPE_SELL_LIMIT);
   g_cpLast=StringFormat("%s %s %s %s lots",fsym,CpDirWord(it.dir),lim?"limit":"stop",DoubleToString(lots,2));
   g_cpLastWarn=false;
   PrintFormat("COPIER: copied lead order #%I64u -> %s %s %s %s lots as #%I64u",it.tk,fsym,CpDirWord(it.dir),lim?"limit":"stop",
               DoubleToString(lots,2),g_cm[m].ft);
  }
// Stop and target: the Lead's distance from its entry, applied to ours. True if a change went through.
bool CpSyncStops(int m,ulong ptk,string sym,int dir,double sl,double tp,double wantSL,double wantTP)
  {
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT); if(pt<=0) return false;
   double tol=pt*0.6;
   wantSL=CpNorm(sym,wantSL);
   wantTP=CpNorm(sym,wantTP);
   bool needSL=(MathAbs(wantSL-sl)>tol), needTP=(MathAbs(wantTP-tp)>tol);
   if(!needSL && !needTP) return false;
   // A level price has already passed can't be set - the server refuses it. Hold that one and try
   // again when it can be (the Lead's own stop usually closes both first).
   double bid=SymbolInfoDouble(sym,SYMBOL_BID), ask=SymbolInfoDouble(sym,SYMBOL_ASK);
   double lvl=(double)SymbolInfoInteger(sym,SYMBOL_TRADE_STOPS_LEVEL)*pt;
   if(needSL && wantSL>0 && ((dir>0 && wantSL>bid-lvl) || (dir<0 && wantSL<ask+lvl))) needSL=false;
   if(needTP && wantTP>0 && ((dir>0 && wantTP<bid+lvl) || (dir<0 && wantTP>ask-lvl))) needTP=false;
   if(!needSL && !needTP) return false;
   CpTouch(m); CpTradeFor(sym);
   if(copyTrade.PositionModify(ptk,needSL?wantSL:sl,needTP?wantTP:tp)){ CpOk(m); return true; }
   CpFail(m,sym+" stop/target move");
   return false;
  }
// A partial close on the Lead: close the same share of ours. Never adds back, never goes below the
// broker's minimum lot.
void CpSyncVolume(int m,ulong ptk,string sym,double vol,double leadVol)
  {
   double step=SymbolInfoDouble(sym,SYMBOL_VOLUME_STEP), vmin=SymbolInfoDouble(sym,SYMBOL_VOLUME_MIN);
   if(step<=0 || g_cm[m].lv0<=0) return;
   double target=MathRound(g_cm[m].fv0*leadVol/g_cm[m].lv0/step)*step;
   if(target<vmin) target=vmin;
   double cut=NormalizeDouble(vol-target,VolumeDigits(step));
   if(cut<step-1e-9 || cut<vmin-1e-9) return;
   CpTouch(m); CpTradeFor(sym);
   if(copyTrade.PositionClosePartial(ptk,cut)){ CpOk(m); PrintFormat("COPIER: lead #%I64u part-closed -> closed %s lots of the copy.",g_cm[m].lt,DoubleToString(cut,2)); }
   else CpFail(m,sym+" partial close");
  }
// A pending copy: keep its level, stop and target on the Lead's (the order must be selected).
void CpSyncOrder(int m,ulong ft,string sym,const CpItem &it)
  {
   double pt=SymbolInfoDouble(sym,SYMBOL_POINT); if(pt<=0) return;
   double tol=pt*0.6;
   double p=OrderGetDouble(ORDER_PRICE_OPEN), sl=OrderGetDouble(ORDER_SL), tp=OrderGetDouble(ORDER_TP);
   double wp=CpNorm(sym,it.open), wsl=CpNorm(sym,it.sl), wtp=CpNorm(sym,it.tp);
   if(MathAbs(wp-p)<=tol && MathAbs(wsl-sl)<=tol && MathAbs(wtp-tp)<=tol) return;
   CpTouch(m); CpTradeFor(sym);
   if(copyTrade.OrderModify(ft,wp,wsl,wtp,ORDER_TIME_GTC,0)) CpOk(m);
   else CpFail(m,sym+" order move");
  }
// The Lead's trade is finished: close or cancel ours. True only once this account's history confirms
// nothing of it is left (a close that filled in part keeps being worked); if the history never says,
// after 10 minutes of it being in neither list.
bool CpCloseCopy(int m)
  {
   ulong ft=g_cm[m].ft;
   if(ft==0) return true;
   if(!CpReady(m)) return false;
   ulong ptk=0; string sym=""; int dir=0; double vol=0,op=0,sl=0,tp=0;
   if(CpFindPos(ft,ptk,sym,dir,vol,op,sl,tp))
     {
      CpTouch(m); CpTradeFor(sym);
      if(copyTrade.PositionClose(ptk)){ CpOk(m); PrintFormat("COPIER: lead #%I64u closed -> closing copy #%I64u",g_cm[m].lt,ft); }
      else { CpFail(m,sym+" close"); CpReportClose(m,"close",sym,dir,vol); }   // v9.20
      return false;
     }
   if(OrderSelect(ft))
     {
      string osym=OrderGetString(ORDER_SYMBOL);
      CpTouch(m); CpTradeFor(osym);
      long ot9=OrderGetInteger(ORDER_TYPE); double ov9=OrderGetDouble(ORDER_VOLUME_CURRENT);   // before the send: it moves what is selected
      if(copyTrade.OrderDelete(ft)){ CpOk(m); PrintFormat("COPIER: lead order #%I64u gone -> cancelling copy #%I64u",g_cm[m].lt,ft); }
      else { CpFail(m,osym+" cancel"); CpReportClose(m,"cancel",osym,(ot9==ORDER_TYPE_BUY_LIMIT || ot9==ORDER_TYPE_BUY_STOP)?1:-1,ov9); }   // v9.20
      return false;
     }
   if(CpConfirmClosed(ft)){ CpReportOk(g_cm[m].lt); return true; }   // v9.20: a refused close, cleared
   if(g_cm[m].goneMs>0 && GetTickCount64()-g_cm[m].goneMs>600000){ CpReportOk(g_cm[m].lt); return true; }
   return false;
  }
// One copy, while its Lead trade is still there.
void CpFollowOne(int m,const CpItem &it)
  {
   if(!CpReady(m)) return;                               // just acted, or backing off after refusals
   ulong ft=g_cm[m].ft;
   ulong ptk=0; string sym=""; int dir=0; double vol=0,op=0,sl=0,tp=0;
   if(CpFindPos(ft,ptk,sym,dir,vol,op,sl,tp))
     {
      double wantSL=(it.sl>0) ? op+(it.sl-it.open) : 0.0;
      double wantTP=(it.tp>0) ? op+(it.tp-it.open) : 0.0;
      CpStampCopy(ft,sym,dir,op,CpNorm(sym,wantSL),CpNorm(sym,wantTP),vol);
      if(CpSyncStops(m,ptk,sym,dir,sl,tp,wantSL,wantTP)) return;
      if(it.pos && g_cm[m].lv0>0 && it.vol<g_cm[m].lv0-1e-8) CpSyncVolume(m,ptk,sym,vol,it.vol);
      return;
     }
   if(ft>0 && OrderSelect(ft))
     {
      string osym=OrderGetString(ORDER_SYMBOL);
      if(!it.pos){ CpSyncOrder(m,ft,osym,it); return; }
      // The Lead's order filled and ours has not: take it at market while the price is still fair,
      // otherwise leave ours working.
      double px=0.0; string why="";
      if(!CpFair(osym,it,px,why)) return;
      CpTouch(m); CpTradeFor(osym);
      if(copyTrade.OrderDelete(ft)){ g_cm[m].ft=0; CpSaveMap(m); CpOpenMarket(m,it,osym); }
      else CpFail(m,osym+" cancel");
      return;
     }
   if(ft==0){ g_cm[m].st=2; CpSaveMap(m); return; }      // it never got going: skipped
   // Neither open nor pending here. Only a CLOSED record in this account's history means it is gone
   // (its own stop or target, or closed by hand) - the lists can be mid-sync after a reconnect.
   // Once gone it is never reopened.
   if(!CpConfirmClosed(ft)) return;
   g_cm[m].st=3; CpSaveMap(m);
  }
// v8.94: the Follow account's daily limit for one copy, per symbol. The limit is the Max trades saved by that
// symbol's own chart on this account (StateKey's name, for that symbol) - or this chart's when the account has
// no chart for it - and the count is today's entries in that symbol, copies included. Asked up to 10 times a
// second while a blocked Lead trade stays open, so the answer is kept for 2 seconds per symbol.
string g_clSym[]; ulong g_clAt[]; bool g_clHit[];
int CpMaxTradesFor(string fsym)
  {
   if(g_ruDayTrades>0) return 0;                       // v9.28: the account's own limit decides (RuleRefuse)
   if(fsym==_Symbol) return g_maxTradesDay;
   string k="MM_"+(string)InpMagic+"_"+fsym+"_maxTrd";
   return GlobalVariableCheck(k) ? (int)GlobalVariableGet(k) : g_maxTradesDay;
  }
bool CpDayLimitFor(string fsym)
  {
   int mx=CpMaxTradesFor(fsym);
   if(mx<=0) return false;
   ulong now=GetTickCount64(); int n=ArraySize(g_clSym), at=-1;
   for(int i=0;i<n;i++) if(g_clSym[i]==fsym){ at=i; break; }
   if(at>=0 && now-g_clAt[at]<2000) return g_clHit[at];
   if(at<0){ at=n; ArrayResize(g_clSym,n+1); ArrayResize(g_clAt,n+1); ArrayResize(g_clHit,n+1); g_clSym[at]=fsym; }
   g_clAt[at]=now; g_clHit[at]=(CountTradesSince(UserDayStartServer(),fsym)>=mx);
   return g_clHit[at];
  }
void CpDayLimitForget(string fsym){ for(int i=0;i<ArraySize(g_clSym);i++) if(g_clSym[i]==fsym) g_clAt[i]=0; }   // a copy was just sent: count again
void CpReconcile(CpItem &items[],ulong &closed[],long fileAge)
  {
   bool canNew=true; string why="";
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)){ canNew=false; why="Algo Trading is off"; }
   // Paused by this chart's own symbol reaching its limit is NOT "off" for the other symbols (8.94): each new
   // copy is checked against its own symbol's limit further down.
   else if(!g_active && !g_pausedByLimit){ canNew=false; why="EA is OFF"; }
   else if(g_leadCap==1){ canNew=false; why="FTMO total over the max"; }
   else if(g_leadCount>1 && InpCopyFrom<=0){ canNew=false; why="2+ Leads - pick one in Inputs"; }
   g_cpStatus=why; g_cpStatusWarn=!canNew;
   ulong now=GetTickCount64();

   // First, every copy we hold: follow its Lead trade, or close it when that is finished.
   for(int m=0;m<ArraySize(g_cm);m++)
     {
      if(g_cm[m].lead!=g_copyLead || g_cm[m].st<=0) continue;
      int li=CpFindItem(items,g_cm[m].lt);
      if(li>=0)
        {
         g_cm[m].goneMs=0;
         if(g_cm[m].st==1) CpFollowOne(m,items[li]);
         else if(g_cm[m].st==2)
           {
            // skipped - unless a send that looked refused went through after all
            double av=0.0; ulong at=CpAdopt(g_cm[m].lt,av);
            if(at>0){ g_cm[m].ft=at; g_cm[m].fv0=av; g_cm[m].lv0=items[li].vol; g_cm[m].st=1; CpSaveMap(m); CpReportOk(g_cm[m].lt); }   // v9.19: the report taken back
           }
         continue;
        }
      // The Lead no longer lists it.
      if(g_cm[m].goneMs==0) g_cm[m].goneMs=now;
      if(g_cm[m].st==1)
        {
         bool isClosed=false;
         for(int k=0;k<ArraySize(closed);k++) if(closed[k]==g_cm[m].lt){ isClosed=true; break; }
         // At once on a close the Lead's history confirmed; otherwise only after a full minute without
         // it in the Lead's live snapshots.
         if(!isClosed && now-g_cm[m].goneMs<CP_GONE_MS) continue;
         if(!CpCloseCopy(m)) continue;                   // sent, or waiting for our history to confirm
         g_cm[m].st=4; CpSaveMap(m);
         continue;
        }
      // Skipped, closed here, or finished: kept an hour, so a Lead trade that reappears is never
      // copied twice, then dropped.
      if(now-g_cm[m].goneMs>3600000) CpForget(m);
     }
   CpCompact();

   // Then Lead trades not copied yet.
   for(int i=0;i<ArraySize(items);i++)
     {
      if(CpFindMap(g_copyLead,items[i].tk)>=0) continue;
      if(GlobalVariableCheck(CpKey(g_copyLead,items[i].tk)+"st")) continue;   // another chart on this account took it
      CpRpSet(items[i].sym,items[i].dir,0.0,0);   // v9.19: for the report
      bool cpFresh=(items[i].pos && items[i].age+fileAge<=CP_MAX_AGE_SEC);   // v9.19: only a trade that could still be copied is told as waiting
      if(!canNew){ if(cpFresh) CpReport(items[i].tk,"wait",why); continue; }   // shown as the status; copied when it can be, while still fresh
      string fsym=CpSymbol(items[i].sym);
      if(fsym==""){ CpSkip(items[i].tk,items[i].sym+" skipped - not on this account"); continue; }
      // This symbol's daily limit (8.94): shown as the status; copied when it can be, while still fresh.
      if(CpDayLimitFor(fsym)){ g_cpStatus=fsym+" daily limit reached"; g_cpStatusWarn=true; if(cpFresh) CpReport(items[i].tk,"wait","daily limit reached"); continue; }
      { string rc,rt; if(RuleRefuse(fsym,0,true,rc,rt)){ CpSkip(items[i].tk,fsym+" skipped - "+rt); continue; } }   // v9.15: this account's own rules
      if(items[i].pos)
        {
         if(items[i].age+fileAge>CP_MAX_AGE_SEC){ CpSkip(items[i].tk,fsym+" skipped - opened too long ago"); continue; }
         CpOpenMarket(-1,items[i],fsym);
        }
      else CpOpenPending(items[i],fsym);
      CpDayLimitForget(fsym);
     }
  }
// Follows only from a settled, connected terminal (after a reconnect this account's own lists resync
// first), and only while the Lead's file is fresh.
void CopyFollowTick()
  {
   if(InpCopyMagic==InpMagic) return;
   if(!CpHedging()){ g_cpStatus="needs a hedging account"; g_cpStatusWarn=true; return; }
   if(!CpSettled()) return;
   bool own=CpOwn("F");
   if(own && !g_ownF) CpLoadMaps();          // just took over from another chart: pick up its copies
   g_ownF=own;
   if(!own || g_copyLead==0) return;          // the panel says why
   string hdr[]; CpItem items[]; ulong closed[];
   if(!CpReadLead(CpFileL(IntegerToString(g_copyLead)),hdr,items,closed)) return;   // mid-write or gone: next time
   long gmt=StringToInteger(hdr[7]);
   g_leadLabel=CpAcctLabel(hdr[3],(ArraySize(hdr)>=11 && StringToDouble(hdr[10])>0) ? StringToDouble(hdr[10]) : StringToDouble(hdr[6]));
   g_leadGmt=gmt; g_leadBal=StringToDouble(hdr[6]); g_leadCap=(int)StringToInteger(hdr[9]);
   long fileAge=(long)TimeGMT()-gmt;
   if(fileAge>CP_FRESH_SEC){ g_cpStatus=""; g_cpStatusWarn=false; return; }   // Lead not running: leave every copy exactly as it is
   g_leadSeq=StringToInteger(hdr[8]);
   CpReconcile(items,closed,fileAge);
  }
// What this Follow account tells the Lead, once a second: who it copies, its risk, why it isn't copying
// if it isn't, and the state of each Lead trade (1 copied, 2 skipped, 3 copied and since closed here,
// 4 closed with the Lead).
void CpFollowWrite()
  {
   if(!g_ownF) return;
   int h=FileOpen(CpFileF(CpLogin()),FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return;
   string risk=CpRiskText();
   FileWriteString(h,StringFormat("H|1|%s|%s|%s|%s|%s|%I64d|%I64d|%s|%d|%s|%s\r\n",CpLogin(),
                   CpClean(AccountInfoString(ACCOUNT_COMPANY)),CpClean(AccountInfoString(ACCOUNT_SERVER)),AccountInfoString(ACCOUNT_CURRENCY),
                   DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE),2),(long)TimeGMT(),g_copyLead,CpClean(risk),
                   g_cpStatusWarn?1:0,(g_cpStatus!="") ? CpClean(g_cpStatus) : "-",DoubleToString(CpAccountSize(),2)));
   int n=0;
   for(int i=0;i<ArraySize(g_cm);i++)
     {
      if(g_cm[i].lead!=g_copyLead || g_cm[i].st<=0) continue;
      FileWriteString(h,StringFormat("M|%I64u|%d\r\n",g_cm[i].lt,g_cm[i].st));
      n++;
     }
   FileWriteString(h,StringFormat("E|%d\r\n",n));
   FileClose(h);
  }
// v8.83: the copier's part of the EA settings Session Terminal receives - the role, the Lead a Follow account
// copies, and how many follow accounts a Lead has. The app uses it to count a Lead's trade and its copies as
// ONE trade (the live boxes, the greeting, nudges) and to show "copied to 2 of 3". The server never logs these
// as a settings change.
string CpSettingsJson()
  {
   string role=(g_copyRole==CR_LEAD) ? "lead" : ((g_copyRole==CR_FOLLOW) ? "follow" : "off");
   return StringFormat(",\"copy_role\":\"%s\",\"copy_lead\":\"%s\",\"copy_followers\":%d",role,
                       (g_copyRole==CR_FOLLOW && g_copyLead>0) ? IntegerToString(g_copyLead) : "",
                       (g_copyRole==CR_LEAD) ? g_cpFollowers : 0);
  }
// This account's risk per trade, as the Lead's panel shows it: "£70", "0.10 lots".
string CpRiskText()
  {
   if(g_riskMode==RISK_FIXED_LOT) return DoubleToString(g_fixedLot,2)+" lots";
   double m=(g_riskMode==RISK_PERCENT) ? CurrentBalance()*g_riskPercent/100.0 : g_riskAmount;
   return CurSymbol()+DoubleToString(m,(MathAbs(m-MathRound(m))<0.005) ? 0 : 2);
  }

//---------------------------------------------------------------- the TRADE COPIER card
// Header: [2] login [3] company [4] server [5] currency [6] balance [7] GMT [8] Lead login [9] risk
// [10] 1 = not copying new trades [11] why [12] account size (8.81+)
bool CpReadFollow(string file,string &hdr[],long &lts[],int &sts[])
  {
   ArrayResize(hdr,0); ArrayResize(lts,0); ArrayResize(sts,0);
   int h=FileOpen(file,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON|FILE_SHARE_READ|FILE_SHARE_WRITE);
   if(h==INVALID_HANDLE) return false;
   bool ok=false; int n=0;
   while(!FileIsEnding(h))
     {
      string ln=FileReadString(h);
      if(ln=="") continue;
      string f[]; int nf=StringSplit(ln,'|',f);
      if(nf<1) continue;
      if(f[0]=="H"){ if(nf>=12) ArrayCopy(hdr,f); continue; }
      if(f[0]=="M" && nf>=3)
        {
         int k=ArraySize(lts); ArrayResize(lts,k+1); ArrayResize(sts,k+1);
         lts[k]=StringToInteger(f[1]); sts[k]=(int)StringToInteger(f[2]); n++;
         continue;
        }
      if(f[0]=="E"){ ok=(nf>=2 && (int)StringToInteger(f[1])==n); break; }
     }
   FileClose(h);
   return ok && ArraySize(hdr)>=12;
  }
// Lead card: one row per Follow account - its risk and state - then the FTMO total, in THIS account's
// currency against FTMO's own limit for it (Nestor trades in pounds: "13K of $400K" read wrong).
void CpLeadRows()
  {
   CpRowsClear();
   if(!CpHedging()){ CpRow("Account","needs a hedging account",COL_PANEL_WARN); return; }
   string me=CpLogin(), myCcy=AccountInfoString(ACCOUNT_CURRENCY);
   bool   ftmo=CpIsFtmo(AccountInfoString(ACCOUNT_COMPANY),AccountInfoString(ACCOUNT_SERVER));
   double tot=0.0; bool totOk=true, anyFtmo=ftmo;
   if(ftmo) tot+=CpAccountSize();
   int rows=0;
   string fname;
   long hf=FileFindFirst("SessionTool_copy_F_*.txt",fname,FILE_COMMON);
   if(hf!=INVALID_HANDLE)
     {
      do
        {
         string hdr[]; long lts[]; int sts[];
         if(!CpReadFollow(fname,hdr,lts,sts)) continue;
         if(hdr[8]!=me) continue;                                  // follows another Lead
         long age=(long)TimeGMT()-StringToInteger(hdr[7]);
         if(age>86400) continue;                                    // not run for a day: no longer listed
         double fb=(ArraySize(hdr)>=13 && StringToDouble(hdr[12])>0) ? StringToDouble(hdr[12]) : StringToDouble(hdr[6]);   // size, else balance
         if(CpIsFtmo(hdr[3],hdr[4])){ anyFtmo=true; double u=CpConvert(fb,hdr[5],myCcy); if(u<0) totOk=false; else tot+=u; }
         if(rows>=CP_ROWS_MAX-2) continue;
         string lbl=CpAcctLabel(hdr[3],fb);
         for(int i=0;i<ArraySize(g_cpRowL);i++)
            if(g_cpRowL[i]==lbl){ int _L=StringLen(hdr[2]); lbl+=" ·"+StringSubstr(hdr[2],(_L>4)?_L-4:0); break; }
         string v="risk "+hdr[9]; color c=COL_PANEL_ACC;
         if(age>CP_FRESH_SEC){ v+=" • not running"; c=COL_PANEL_WARN; }
         else if(hdr[10]=="1"){ v+=" • "+hdr[11]; c=COL_PANEL_WARN; }
         else
           {
            int open=ArraySize(g_leadIds), copied=0, missed=0;
            for(int i=0;i<open;i++)
               for(int j=0;j<ArraySize(lts);j++)
                  if((ulong)lts[j]==g_leadIds[i]){ if(sts[j]==2) missed++; else copied++; break; }
            if(open==0)             v+=" • ready";
            else if(missed>0)     { v+=" • missed "+IntegerToString(missed); c=COL_PANEL_WARN; }
            else if(copied==open)   v+=" • copied";
            else                    v+=" • copying";
           }
         CpRow(lbl,v,c); rows++;
        }
      while(FileFindNext(hf,fname));
      FileFindClose(hf);
     }
   g_cpFollowers=rows;
   if(rows==0) CpRow("Followers","none yet",COL_PANEL_LBL);
   g_copyOverCap=false;
   if(anyFtmo)
     {
      double cap=CpFtmoCap(myCcy);
      if(cap<=0) cap=CpConvert(400000.0,"USD",myCcy);
      string cs=CurSymbol();
      if(!totOk || cap<=0) CpRow("FTMO total","can't convert the currencies",COL_PANEL_LBL);
      else
        {
         g_copyOverCap=(tot>cap);
         color tc=(tot>cap*0.9) ? COL_PANEL_WARN : COL_PANEL_LBL;
         CpRow("FTMO total",cs+CpFmtK(tot)+" of "+cs+CpFmtK(cap)+" max"+(g_copyOverCap?" - over":""),tc);
        }
     }
  }
// Follow card: where it copies from, why it isn't copying (if it isn't), and the last copy.
void CpFollowRows()
  {
   CpRowsClear();
   if(!CpHedging()){ CpRow("Account","needs a hedging account",COL_PANEL_WARN); return; }
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)){ CpRow("Copying","paused - not connected",COL_PANEL_WARN); return; }
   if(!g_ownF){ CpRow("Copying","starting, or done by another chart",COL_PANEL_LBL); return; }
   string from; color c=COL_PANEL_WARN;
   if(g_copyLead==0)                                               from=(g_leadCount>1) ? "2+ Leads - pick in Inputs" : "no Lead running";
   else if(g_leadGmt==0 || (long)TimeGMT()-g_leadGmt>CP_FRESH_SEC) from=(g_leadLabel!="" ? g_leadLabel+" • " : "")+"not running";
   else { from=g_leadLabel+" • live"; c=COL_PANEL_ACC; }
   CpRow("Copying from",from,c);
   if(g_cpStatusWarn && g_cpStatus!="") CpRow("Not copying",g_cpStatus,COL_PANEL_WARN);
   CpRow("Last copy",(g_cpLast!="") ? g_cpLast : "none yet",g_cpLastWarn ? COL_PANEL_WARN : ((g_cpLast!="") ? COL_PANEL_BTX : COL_PANEL_LBL));
  }
void CpPanelRefresh()
  {
   string sig=CopyRoleText();
   for(int i=0;i<ArraySize(g_cpRowL);i++) sig+="|"+g_cpRowL[i]+"="+g_cpRowV[i]+"#"+IntegerToString((int)g_cpRowC[i]);
   if(sig==g_cpSig) return;
   g_cpSig=sig;
   BuildPanel();
  }

//---------------------------------------------------------------- role + ticks
// The role belongs to the ACCOUNT (a terminal global variable), so every chart on it agrees and a
// symbol switch on the chart can't quietly turn the Lead off. It acts only once held for 3 seconds.
void CopySetRole(ENUM_COPY_ROLE r)
  {
   if(r==g_copyRole) return;
   string me=CpLogin();
   if(g_copyRole==CR_LEAD)   FileDelete(CpFileL(me),FILE_COMMON);    // followers see no Lead at once
   if(g_copyRole==CR_FOLLOW) FileDelete(CpFileF(me),FILE_COMMON);
   CpRelease(); g_ownF=false;
   g_copyRole=r; g_roleAtMs=GetTickCount64();
   GlobalVariableSet("MMC_ROLE_"+me,(double)r);
   if(r!=CR_FOLLOW) GlobalVariableDel("MMC_FOLAT_"+me); else if(!GlobalVariableCheck("MMC_FOLAT_"+me)) GlobalVariableSet("MMC_FOLAT_"+me,(double)TimeGMT());   // v9.18
   GlobalVariablesFlush();
   g_copyLeadSig=""; g_cpLast=""; g_cpLastWarn=false; g_cpStatus=""; g_cpStatusWarn=false;
   if(r==CR_FOLLOW){ CpLoadMaps(); CpPickLead(); if(g_execMode) ToggleExecMode(); }
   PrintFormat("COPIER: this account (%s) is now %s.",me,CopyRoleText());
   CopierSlowTick();
  }
// v9.18 (Nestor, 29 Oct 2026: "when an account is the follow account trading on that account should not be allowed"): a Follow takes the
// Lead's trades only. A position or a pending order on it that the copier did not place - the copier stamps its own with InpCopyMagic and
// "STC <lead ticket>"; MT5's own chart and phone app place theirs with none - is closed or deleted at once, as the order rules' close-
// elsewhere does: each chart its own symbol's, the first chart the symbols with no chart, each tried once every 30 s at most. Only one opened
// since the account became a Follow (MMC_FOLAT_<login>): a trade it already had when it was made a Follow runs on. Said on the chart, to
// the app and, as the close's reason ("fol"), on the phone. Copies are never touched.
ulong g_folTk[]; long g_folTry[]; ulong g_folDone[];
bool FolDone(ulong id){ for(int i=0;i<ArraySize(g_folDone);i++) if(g_folDone[i]==id) return true; return false; }
// Why a position closed, for every chart: each chart's EA sends a close event for every close on the account and the server keeps the
// first to arrive, so a reason only the closing chart knew ("fol", "pc", the aimed target's "tp") mostly reached the phone as "ea" - seen on
// the demo's 9 charts, 29 Oct 2026. The chart that decides leaves it in a temporary terminal variable (gone with MT5) every chart reads.
string WhyKey(ulong id){ return "MMC_WHY_"+IntegerToString((long)id); }
void   WhySet(ulong id,string why){ string k=WhyKey(id); GlobalVariableTemp(k); GlobalVariableSet(k,(why=="fol") ? 1.0 : (why=="pc") ? 2.0 : 3.0); }
void   WhyDrop(ulong id){ GlobalVariableDel(WhyKey(id)); }
string WhyGet(ulong id){ string k=WhyKey(id); if(!GlobalVariableCheck(k)) return ""; double v=GlobalVariableGet(k); return (v==1.0) ? "fol" : (v==2.0) ? "pc" : (v==3.0) ? "tp" : ""; }
bool FolTryNow(ulong tk,long nowUtc)
  {
   int n=ArraySize(g_folTk), at=-1;
   for(int j=0;j<n;j++) if(g_folTk[j]==tk){ at=j; break; }
   if(at>=0 && nowUtc-g_folTry[at]<30) return false;
   if(at<0){ if(n>=32){ ArrayRemove(g_folTk,0,1); ArrayRemove(g_folTry,0,1); n--; } ArrayResize(g_folTk,n+1); ArrayResize(g_folTry,n+1); at=n; g_folTk[at]=tk; }
   g_folTry[at]=nowUtc; return true;
  }
void FolTick()
  {
   if(g_copyRole!=CR_FOLLOW || InpCopyMagic==InpMagic || g_aside) return;   // copies not told apart from the rest: nothing closed
   string k="MMC_FOLAT_"+CpLogin(); if(!GlobalVariableCheck(k)) GlobalVariableSet(k,(double)TimeGMT());
   long since=(long)GlobalVariableGet(k), nowUtc=(long)TimeGMT(); bool closer=RuCloser();
   string lead=(g_copyLead>0) ? IntegerToString(g_copyLead) : "its Lead";
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i); if(tk==0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetInteger(POSITION_MAGIC)==InpCopyMagic) continue;                    // a copy: never touched
      string sy=PositionGetString(POSITION_SYMBOL);
      if(sy!=_Symbol && !(closer && !RuHasChart(sy))) continue;
      long tsrv=(long)PositionGetInteger(POSITION_TIME), tutc=tsrv-SrvOffAt((datetime)tsrv);
      if(tutc<since) continue;                                                           // it had it before it was made a Follow
      if(!FolTryNow(tk,nowUtc)) continue;
      ulong id=(ulong)PositionGetInteger(POSITION_IDENTIFIER); double vol=PositionGetDouble(POSITION_VOLUME);
      int n=ArraySize(g_folDone); if(n>=32){ ArrayRemove(g_folDone,0,1); n--; } ArrayResize(g_folDone,n+1); g_folDone[n]=id;   // its close event says why
      WhySet(id,"fol");                                                                  // ...on every chart's
      if(trade.PositionClose(tk))
        {
         string m="Closed "+sy+" "+DoubleToString(vol,2)+": this account copies "+lead+", trade on the Lead.";
         Print("Session Terminal copier: ",m); Flash(m);
        }
      else Print("Session Terminal copier: could not close ",sy," #",tk," (",trade.ResultRetcode(),")");
     }
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong tk=OrderGetTicket(i); if(tk==0 || !OrderSelect(tk)) continue;
      if(OrderGetInteger(ORDER_MAGIC)==InpCopyMagic) continue;                           // the copier's pending copy: never touched
      long ot=OrderGetInteger(ORDER_TYPE);
      if(ot!=ORDER_TYPE_BUY_LIMIT && ot!=ORDER_TYPE_SELL_LIMIT && ot!=ORDER_TYPE_BUY_STOP && ot!=ORDER_TYPE_SELL_STOP && ot!=ORDER_TYPE_BUY_STOP_LIMIT && ot!=ORDER_TYPE_SELL_STOP_LIMIT) continue;
      string sy=OrderGetString(ORDER_SYMBOL);
      if(sy!=_Symbol && !(closer && !RuHasChart(sy))) continue;
      long tsrv=(long)OrderGetInteger(ORDER_TIME_SETUP), tutc=tsrv-SrvOffAt((datetime)tsrv);
      if(tutc<since) continue;
      if(!FolTryNow(tk,nowUtc)) continue;
      if(trade.OrderDelete(tk))
        {
         string m="Deleted the "+sy+" order: this account copies "+lead+", trade on the Lead.";
         Print("Session Terminal copier: ",m); Flash(m);
        }
      else Print("Session Terminal copier: could not delete order ",sy," #",tk," (",trade.ResultRetcode(),")");
     }
  }
void CopierSlowTick()
  {
   if(AccountInfoInteger(ACCOUNT_LOGIN)>0)
     {
      string k="MMC_ROLE_"+CpLogin();
      ENUM_COPY_ROLE want=GlobalVariableCheck(k) ? (ENUM_COPY_ROLE)(int)GlobalVariableGet(k) : CR_OFF;
      if(want!=g_copyRole)
        {
         g_copyRole=want; g_roleAtMs=GetTickCount64(); g_ownF=false;
         if(want==CR_FOLLOW){ CpLoadMaps(); CpPickLead(); }
        }
     }
   if(InpCopyMagic==InpMagic)          { CpRowsClear(); if(g_copyRole!=CR_OFF) CpRow("Copier","copy magic = EA magic",COL_PANEL_WARN); }
   else if(g_copyRole==CR_LEAD)          CpLeadRows();
   else if(g_copyRole==CR_FOLLOW)      { CpPickLead(); CpFollowWrite(); CpFollowRows(); }
   else                                  CpRowsClear();
   CpPanelRefresh();
  }
void CopierTick()
  {
   if(g_copyRole==CR_LEAD)        CopyLeadTick();
   else if(g_copyRole==CR_FOLLOW) CopyFollowTick();
   static ulong s_slow=0;
   ulong now=GetTickCount64();
   if(now-s_slow>=1000){ s_slow=now; CopierSlowTick(); }
  }

//==================================================================
//  v9.08  STANDING ASIDE FOR THE MT5 VPS
//==================================================================
// Nestor, 23 Oct 2026 - his EA moved to MetaQuotes' VPS that night, and he said "ok" to "make the EA on your PC step aside by itself
// whenever the VPS copy is running, so you could open MT5 on the PC any time". Algo Trading off on the PC stops its trading but not
// the EA: it still sent prices, synced trades and answered the app, so one account's two copies did everything twice, and with Algo
// Trading on they could both move a stop or take a partial. Now the copy on the VPS (TERMINAL_VPS) tells Session Terminal it is
// running every 2 minutes (st_ea_vps); a copy anywhere else on the same account asks (every minute once the account has had a VPS
// copy, else every 10), and while the VPS copy was heard in the last 5 minutes it stands aside: no trade management, no orders,
// nothing sent, its live line shut - the panel's Status and the chart's line say so. When the VPS copy goes quiet (stopped,
// expired) it takes over again by itself, within about 6 minutes. One chart per account asks; the others read its answer.
#define VPS_ALIVE   300        // seconds: a VPS copy heard this recently is running
#define VPS_REPORT  120        // seconds between the VPS copy's reports
string VpsKey(string f){ return "MM_VPS_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+f; }
// v9.10 (Nestor, 23 Oct 2026: "can you not add this in the app so its easier in the EA panel?" - the Trade Copier's role, set
// only on the panel in MT5 until then): the role the member picked in Session Terminal (Live Charts' EA panel, Settings > MT5)
// comes with the VPS check (st_ea_vps2) - so it also reaches a copy standing aside for the MT5 VPS, which feeds the Follow
// accounts on its PC and has no live line. A wish newer than the last one applied on this MT5 is applied once; one over a day
// old is for an MT5 that was running then, not a new one. Follow is never set on the VPS (no other MT5 there to copy).
void CopyWish(string role,long at)
  {
   if(at<=0 || (role!="off" && role!="lead" && role!="follow") || AccountInfoInteger(ACCOUNT_LOGIN)<=0) return;
   string k="MMC_WISH_"+CpLogin();
   if(GlobalVariableCheck(k) && GlobalVariableGet(k)>=(double)at) return;
   GlobalVariableSet(k,(double)at);
   if((long)TimeGMT()-at>86400) return;
   ENUM_COPY_ROLE r=(role=="lead") ? CR_LEAD : ((role=="follow") ? CR_FOLLOW : CR_OFF);
   if(r==CR_FOLLOW && g_onVps){ Print("COPIER: Follow is not set on the MT5 VPS - a Follow account copies a Lead in another MT5 on the same computer."); return; }
   if(r==g_copyRole) return;
   Print("COPIER: role set in Session Terminal.");
   if(r==CR_FOLLOW) GlobalVariableSet("MMC_FOLAT_"+CpLogin(),(double)at);   // v9.18: a Follow since the member asked for it
   CopySetRole(r);
  }
// The account's copier role as set on any chart of it here (CopySetRole keeps it in a terminal global variable): a chart standing
// aside runs no copier tick, so it is brought into line here
void CpRoleSync()
  {
   if(AccountInfoInteger(ACCOUNT_LOGIN)<=0) return;
   string k="MMC_ROLE_"+CpLogin();
   ENUM_COPY_ROLE want=GlobalVariableCheck(k) ? (ENUM_COPY_ROLE)(int)GlobalVariableGet(k) : CR_OFF;
   if(want==g_copyRole) return;
   g_copyRole=want; g_roleAtMs=GetTickCount64(); g_ownF=false;
   if(want==CR_FOLLOW){ CpLoadMaps(); CpPickLead(); }
   BuildPanel();
  }
// the VPS copy reporting: 0 when heard; any other copy asking: seconds since the VPS copy was last heard, -1 never; -2 no answer.
// v9.10: the answer also carries the copier role set in the app ("<age>|<role>|<when>"), applied by CopyWish
int VpsCall(bool report)
  {
   int p=StringFind(InpLiveURL,"/functions/");
   if(p<0) return -2;
   string url=StringSubstr(InpLiveURL,0,p)+"/rest/v1/rpc/st_ea_vps2";
   string body=StringFormat("{\"p_token\":\"%s\",\"p_login\":\"%I64d\",\"p_vps\":%s}",g_syncTokenEff,AccountInfoInteger(ACCOUNT_LOGIN),report ? "true" : "false");
   char post[]; StringToCharArray(body,post,0,StringLen(body),CP_UTF8);
   char res[]; string rh;
   string hdr="Content-Type: application/json\r\napikey: "+SYNC_KEY+"\r\n";
   int code=WebRequest("POST",url,hdr,1500,post,res,rh);
   if(code!=200) return -2;
   string r=CharArrayToString(res,0,WHOLE_ARRAY,CP_UTF8);
   StringReplace(r,"\"",""); StringTrimLeft(r); StringTrimRight(r);
   if(StringLen(r)==0 || r=="null") return -2;
   string f[]; int nf=StringSplit(r,'|',f);
   if(nf<1) return -2;
   if(nf>=3) CopyWish(f[1],(long)StringToInteger(f[2]));
   return (int)StringToInteger(f[0]);
  }
void AsideSet(bool on)
  {
   if(on==g_aside) return;
   g_aside=on;
   if(on)
     {
      g_execMode=false; HideAllVisuals();
      Print("Session Terminal: this account's EA is running on your MT5 VPS - this copy stands aside (no trade management, no orders, nothing sent) while it runs.");
     }
   else
     {
      g_syncCatchupPending=(StringLen(g_syncTokenEff)>0);   // whatever happened meanwhile, as after a reconnect
      Print("Session Terminal: the MT5 VPS copy of this EA has gone quiet - this copy takes over.");
     }
   BuildPanel(); DrawHint(); ChartRedraw();
  }
// v9.27 (29 Dec 2026): MT5 throws away a terminal global variable nobody used for 4 weeks when it starts, and goes by the file, which is
// only written by a flush or a proper close. A cloud MT5 is ended from outside, so on an account nobody touched for a month the file still
// had last month's times: a member's Lead came back from a restart with its copier off. Reading a value counts as using it, so the
// EA's own lasting ones are read (never written: another chart may be changing one) and the file saved, a minute after a start
// and every 6 hours, by one chart. Per-trade values are left to age out as before.
#define KEEP_EVERY  21600000   // ms between saves
void KeepTick()
  {
   static ulong s_at=0; static bool s_first=true;
   ulong now=GetTickCount64();
   if(s_at==0){ s_at=now; return; }
   if(now-s_at<(ulong)(s_first ? 60000 : KEEP_EVERY)) return;
   s_at=now; s_first=false;
   if(MQLInfoInteger(MQL_TESTER)!=0 || AccountInfoInteger(ACCOUNT_LOGIN)<=0 || !RuCloser()) return;
   string pre[]={"MM_","MTM_","MMC_ROLE_","MMC_WISH_","MMC_FOLAT_","STAIMG_"};
   int kept=0;
   for(int i=GlobalVariablesTotal()-1;i>=0;i--)
     {
      string nm=GlobalVariableName(i);
      for(int k=0;k<ArraySize(pre);k++)
         if(StringFind(nm,pre[k])==0){ double v=0; if(GlobalVariableGet(nm,v)) kept++; break; }
     }
   GlobalVariablesFlush();
   PrintFormat("Session Terminal: %d saved settings kept.",kept);
  }
// At the start and once a second (OnTimer): the VPS copy reports, any other copy asks when due
void AsideTick(bool start)
  {
   if(g_onVps || StringLen(g_syncTokenEff)==0 || MQLInfoInteger(MQL_TESTER)!=0 || AccountInfoInteger(ACCOUNT_LOGIN)<=0)
     {
      AsideSet(false);
      if(!g_onVps || StringLen(g_syncTokenEff)==0 || AccountInfoInteger(ACCOUNT_LOGIN)<=0) return;
      double tv=(double)TimeGMT(), cv=GlobalVariableCheck(VpsKey("chk")) ? GlobalVariableGet(VpsKey("chk")) : 0.0;
      if(tv-cv>=VPS_REPORT)
        {
         GlobalVariableSet(VpsKey("chk"),tv);
         if(VpsCall(true)<0) GlobalVariableSet(VpsKey("chk"),tv-VPS_REPORT+30);   // not heard: again in 30 seconds
        }
      return;
     }
   double t=(double)TimeGMT();
   double chk=GlobalVariableCheck(VpsKey("chk")) ? GlobalVariableGet(VpsKey("chk")) : 0.0;
   double seen=GlobalVariableCheck(VpsKey("seen")) ? GlobalVariableGet(VpsKey("seen")) : 0.0;
   if(start) g_vpsT0=GetTickCount();
   // v9.09: every minute once this account has had a VPS copy, and for the first 15 minutes after a start (Nestor's first 9.08, 23 Oct 2026:
   // compiled on the PC, then migrated - the PC copy started a minute before the VPS one, heard "never", and would only have asked
   // again 10 minutes later); else every 10
   int every=((seen>0 && t-seen<86400) || GetTickCount()-g_vpsT0<900000 || g_copyRole!=CR_OFF) ? 60 : 600;   // v9.10: + the copier in use
   if(start || t-chk>=every)
     {
      GlobalVariableSet(VpsKey("chk"),t);
      int age=VpsCall(false);
      if(age==-2){ if(start && seen>0 && t-seen<86400) g_vpsHold=true; }   // no answer: as we were (at the start: aside if it had a VPS copy today)
      else
        {
         g_vpsHold=false;
         seen=(age>=0) ? t-age : 0.0;
         GlobalVariableSet(VpsKey("seen"),seen);
        }
     }
   AsideSet(g_vpsHold || (seen>0 && t-seen<VPS_ALIVE));
  }

//==================================================================
//  STANDARD EVENT HANDLERS
//==================================================================
int OnInit()
  {
   g_eaStartMs=GetTickCount();
   RulesLoad(true);   // v9.15: the account's order rules, before any order
   // Build stamp - printed the instant the EA loads, so the Experts log proves which
   // build is actually running on the chart (a recompile does not re-attach the EA).
   Print("=== MinimalistManager v9.20 loaded (history waiting at the server's depth is kept current; a copy a Follow cannot close is told to the app at once; a copy a Follow did not take too, with the broker's reason; candles kept per broker: every candle sent says this MT5's server; a Follow account trades only the Lead's copies: anything opened on it in MT5 is closed; a typed target banks its distance from the real fill: MT5's TP and the EA's close both sit at the target plus the slippage this account has shown, whichever fires first; order rules from Session Terminal: locks for the day, the session and a break, the time between entries, the money at risk, the allowed symbols; BE halfway between the entry and the TP, the trailing / partial steps parked clear of the TP on every unit; MT5's messages and Algo Trading on or off, to Session Terminal; alerts on drawings from Session Terminal: a trend line or ray followed tick by tick, a rectangle or channel rings when price enters or leaves it; Live Charts: this chart's prices streamed to Session Terminal while its Live Charts tab shows them - 2 a second in your session, every 2 s with a trade open, every 5 s otherwise - and today's 1-minute candles when it asks; tick volume with every candle sent, and the older candles a volume profile in Practice Replay asks for; price alerts from Session Terminal, sent to your phone; 1-minute candles for the live chart; a live line to Session Terminal: the live chart updates every second, 3 hours a day; the BE line on Session Terminal's live chart; a year of M1 and M5 for Practice Replay, carried on after MT5's bar limit is raised; daily limit per symbol; copies checked 40x a second; the panel title is the account; trade copier: Lead / Follow between your own accounts, reported to Session Terminal; the panel scrolls at one height; FTMO total by account size) ===");
   Print("=== MinimalistManager v5.7 notes (BE-offset ladder now sweeps EVERY level from +0R to +1R in 0.05R steps, arms itself off the price path so it runs on EVERY trade instead of only ones moved to BE, and reports a stop-never-moved baseline so locking in can be judged against doing nothing. v5.6 kept: the sweep freeze fix and the heartbeat) ===");
   // ---- Validate inputs ----
   if(InpMinSLpips<=0 || InpMaxSLpips<=0)
     { Print("Minimalist Manager: Min/Max SL must be greater than 0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiskMode==RISK_PERCENT && InpRiskPercent<=0)
     { Print("Minimalist Manager: Risk percentage must be greater than 0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiskMode==RISK_AMOUNT && InpRiskAmount<=0)
     { Print("Minimalist Manager: Risk amount must be greater than 0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiskMode==RISK_FIXED_LOT && InpFixedLot<=0)
     { Print("Minimalist Manager: Fixed lot must be greater than 0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpTP_On && InpTP_Val<=0)
     { Print("Minimalist Manager: Take-profit target must be greater than 0."); return INIT_PARAMETERS_INCORRECT; }

   // CLEAN SLATE. OnDeinit purges MTM_* objects on a clean unload, but a killed terminal skips
   // deinit and the saved chart file resurrects the orphans on next start - a frozen "SL 4.0
   // pips" line at a day-old price, which nothing then owned or moved (seen 2026-08-20, twice).
   // Delete every line/label this EA has ever drawn and rebuild only what current state wants.
   DeleteByPrefix("MTM_LINE_");
   DeleteByPrefix("MTM_TXT_");
   Comment("");                      // v8.80: messages no longer use the corner; clear one an older build left

   g_orderKind=InpOrderKind;
   g_riskMode =InpRiskMode;
   g_riskPercent=InpRiskPercent; g_riskAmount=InpRiskAmount; g_fixedLot=InpFixedLot;
   g_minSL=InpMinSLpips; g_maxSL=InpMaxSLpips; g_beOffset=InpBE_Offset; g_beRR=InpBE_RR; g_useBE=InpUseBE;
   if(g_minSL>g_maxSL){ double t=g_minSL; g_minSL=g_maxSL; g_maxSL=t;   // auto-correct if reversed
                        Print("Minimalist Manager: Min SL exceeded Max SL - values swapped."); }
   g_tpMode=InpTPMode; g_beOffMode=InpBE_OffMode;
   g_tpOn[0]=InpTP_On; g_tpVal[0]=InpTP_Val; g_tpPct[0]=InpTP_Pct;
   for(int i=1;i<6;i++){ g_tpOn[i]=false; g_tpVal[i]=0; g_tpPct[i]=0; }

   g_scaleLock=InpScaleLock; g_scalePadPips=InpScalePadPips; g_maxTradesDay=InpMaxTradesDay;

   // Scale the whole panel by the display DPI so it renders the same on every screen.
   int _dpi=(int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   g_ui=(_dpi>0)?(double)_dpi/96.0:1.0;
   g_ui=1.0+(g_ui-1.0)*0.6;   // soften DPI scaling so the panel doesn't balloon on high-DPI screens
   g_ui*=0.8;                 // compact default panel size on every display
   if(g_ui<0.55) g_ui=0.55;
   if(g_ui>2.2) g_ui=2.2;
   g_panelOpen=InpStartOpen; PX=InpPanelX; PY=InpPanelY;

   // resolve the execution-mode key from the typed character
   string ek=InpExecKeyChar; StringToUpper(ek);
   g_execKeyChar = (StringLen(ek)>0) ? ek : "O";
   g_execKey = (StringLen(ek)>0) ? (int)StringGetCharacter(ek,0) : 79;

   // Restore previously saved settings (overrides the defaults above if found).
   LoadState();

   g_point=SymbolInfoDouble(_Symbol,SYMBOL_POINT);
   g_digits=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(g_point<=0)
     { Print("Minimalist Manager: invalid symbol point size."); return INIT_FAILED; }
   g_pip=PipSize();
   if(g_pip<=0) g_pip=g_point;       // final safety net so divisions never hit zero
   g_volStep=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   g_volMin =SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   g_volMax =SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   g_volDigits=VolumeDigits(g_volStep);

   trade.SetExpertMagicNumber(InpMagic);
   // Only the starting value: SendOne recomputes this per market order from the stop distance.
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFillingBySymbol(_Symbol);

   ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,true);   // needed for hover + click execute
   // v8.85 (Nestor, 30 Sep: "improve the speed of the copying from LEAD to FOLLOW"): 40x a second, so a Follow
   // account sees a new Lead trade within 25 ms instead of up to 100 - the Lead already writes the moment its
   // trade fills (OnTradeTransaction), so this wait was the only part of a copy the EA itself added. The labels
   // keep their 100 ms rhythm and the once-a-second work stays gated in OnTimer.
   EventSetMillisecondTimer(25);
   ChartSetInteger(0,CHART_EVENT_MOUSE_WHEEL,true);  // wheel zoom re-pins the line labels

   // If the terminal was closed over the day boundary, the pause would otherwise sit there
   // until the first tick arrived. Settle it now.
   RefreshDayCount();
   if(g_pausedByLimit && !g_active && ((g_maxTradesDay>0 && g_tradesToday<g_maxTradesDay) || g_ruDayTrades>0))   // v9.28: or the account's own limit has taken over
     { g_active=true; g_pausedByLimit=false; SaveState(); }

   if(MQLInfoInteger(MQL_TESTER))
      Print("Minimalist Manager is a discretionary manual tool and does not trade on its own in the Strategy Tester.");
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      Print("Minimalist Manager: Algo Trading is disabled - enable it to place trades.");

   // Remember the sync token across re-attaches: if you typed one, save it; if the input is
   // empty (e.g. re-opened from the Navigator, or after a recompile), restore the last saved one.
   g_syncTokenEff = InpSyncToken;
   StringTrimLeft(g_syncTokenEff); StringTrimRight(g_syncTokenEff);
   if(StringLen(g_syncTokenEff)>0) SyncTokenSave(g_syncTokenEff);
   else { g_syncTokenEff=SyncTokenLoad(); if(StringLen(g_syncTokenEff)>0) Print("Session Terminal: restored saved sync token."); }
   if(StringLen(g_syncTokenEff)>0) PrintFormat("Session Terminal: active sync token %s (sync is always on while a token is set).",SyncTokenMasked());
   else Print("Session Terminal: no sync token set - type it in the inputs once and it will be remembered.");

   g_syncCatchupPending = (StringLen(g_syncTokenEff)>0);

   // v8.80 trade copier: this chart's lock id, the copy magic, and the account's role.
   g_copyInst=(double)(ChartID()%4000000000000000)+1.0;
   copyTrade.SetExpertMagicNumber(InpCopyMagic);
   CpLoadSymbolMap();
   if(InpCopyMagic==InpMagic) Print("COPIER: the copy magic number must differ from the EA's own - the copier stays off.");
   if(AccountInfoInteger(ACCOUNT_LOGIN)>0)
     {
      string _rk="MMC_ROLE_"+CpLogin();
      if(GlobalVariableCheck(_rk)) g_copyRole=(ENUM_COPY_ROLE)(int)GlobalVariableGet(_rk);
     }
   g_roleAtMs=GetTickCount64();
   if(g_copyRole==CR_FOLLOW){ CpLoadMaps(); CpPickLead(); }

   BuildPanel();
   AccountLabel(true);                 // v8.85: the account is the panel's title; clears 8.84's chart label
   if(g_scaleLock) ApplyScaleLock();   // frame the chart on load if locking is on
   // Work any post-mortems left over from a previous run. This is why the replay reads
   // BARS and not ticks: a trade that closed while the terminal was off still resolves
   // the next time the EA starts, using history that was there all along.
   BrokerDstDetect();  // v8.7: which daylight-saving dates the server clock follows (before anything is converted)
   PM_Sweep();
   // Trade Replay's candle exports (the catch-up and the queue) run from the timer once the live line has joined (or after 20 s) -
   // v9.15, 25 Oct 2026: here they held a new chart's start for up to their 8-second budget whenever a trade's candles were queued,
   // so a chart Live Charts opened said hello 4-9 s late (1.6 s with an empty queue)
   g_ceInitDue=true;
   HB_Load(); HB_AddSymbol(_Symbol); HB_ScanSymbols();   // v8.7: deep replay history for what you trade

   g_inCloud=(StringFind(TerminalInfoString(TERMINAL_PATH),"C:\\ST\\")==0);   // v9.11 (23 Oct 2026): says so in its "hi" and settings, so the app can warn when the same account also runs on a PC
   g_onVps=(TerminalInfoInteger(TERMINAL_VPS)!=0);   // v9.08: on MetaQuotes' VPS this copy reports; anywhere else it stands aside while that one runs
   if(g_onVps) Print("Session Terminal: running on your MT5 VPS - a copy of this EA on your PC stands aside while this one runs.");
   AsideTick(true);

   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   SaveState();                      // remember all settings for next launch
   EventKillTimer();
   LwClose();                                        // v8.98: the live line goes with the EA
   CpRelease();                                      // v8.80: another chart on this account may take over copying at once
   ChartSetInteger(0,CHART_MOUSE_SCROLL,true);       // the panel may have been holding the chart still
   ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,false);
   DeleteByPrefix(PFX);
   Comment("");
   ChartRedraw();
  }

// Bottom-right readout: time to next candle close + current spread.
void DrawInfoReadout()
  {
   string nCD=PFX+"CD", nSP=PFX+"SP";

   // ---- candle countdown ----
   int    secs=PeriodSeconds((ENUM_TIMEFRAMES)_Period);
   long   left=(long)(iTime(_Symbol,(ENUM_TIMEFRAMES)_Period,0)+secs-TimeCurrent());
   if(left<0) left=0;
   string cd;
   if(secs>=3600) cd=StringFormat("%02d:%02d:%02d",(int)(left/3600),(int)((left%3600)/60),(int)(left%60));
   else           cd=StringFormat("%02d:%02d",(int)(left/60),(int)(left%60));

   // ---- spread (in pips) ----
   double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double spr=(g_pip>0)?(ask-bid)/g_pip:0;

   ObjectDelete(0,nSP);   // single-line layout: second label no longer used
   mkLabelBR(nCD,12,12,StringFormat("Candle %s | Spread %.1f",cd,spr),ChartTextColour(),9);
  }

// Runs every few seconds from OnTimer, and once from OnInit.
//
// THE OLD BUG: this was throttled on TimeCurrent(), which is the time of the last tick. When
// the market is closed TimeCurrent() stands still, so the difference never reached 5 and the
// check simply did not run - and even when it did, the day boundary it compared against had
// been computed from that same frozen clock, so Friday's trades were still counted as "today".
// The cap therefore stayed "reached" all weekend and the EA never woke up.
//
// Now: TimeGMT() drives the throttle (it advances with or without ticks), the day boundary is
// computed from a trusted broker offset, and a CHANGE OF DAY on its own is enough to lift the
// pause - it no longer has to also satisfy a trade count derived from a stale clock.
void DailyLimitTick()
  {
   if(DayCapSym()<=0)
     {
      if(g_ruDayTrades>0 && g_pausedByLimit && !g_active){ g_active=true; g_pausedByLimit=false; UpdateManageLine(); BuildPanel(); SaveState(); }   // v9.28: paused by the box before the account's own limit took over
      return;
     }

   static datetime _dlChk = 0;
   if((long)TimeGMT() - (long)_dlChk < 5) return;
   _dlChk = TimeGMT();

   static int _dayIdx = -1;
   int  today  = UserDayIndex();
   bool newDay = (_dayIdx != -1 && today != _dayIdx);
   _dayIdx = today;

   RefreshDayCount();          // recounts against the new day: normally back to zero

   // A new day has begun -> the cap resets, whatever happened yesterday.
   if(newDay && g_pausedByLimit)
     {
      g_pausedByLimit = false;
      if(g_tradesToday < g_maxTradesDay) g_active = true;
      UpdateManageLine(); BuildPanel(); SaveState();
      return;
     }

   // Cap reached today -> shut down for the rest of the day.
   if(g_tradesToday >= g_maxTradesDay && g_active)
     {
      g_active = false; g_execMode = false; g_pausedByLimit = true;
      ClearEntryLines(); UpdateManageLine(); BuildPanel(); SaveState();
      return;
     }

   // Paused, but the count says we are under the cap (e.g. a deal was removed) -> resume.
   if(g_pausedByLimit && !g_active && g_tradesToday < g_maxTradesDay)
     {
      g_active = true; g_pausedByLimit = false;
      UpdateManageLine(); BuildPanel(); SaveState();
     }
  }

// Re-pin the line labels whenever the visible chart changed - price range, scroll position or size.
// MT5 sends CHARTEVENT_CHART_CHANGE in bursts while you drag and not at all for some scrolls, so
// labels (placed in pixels) sat detached from their lines until the next event caught them up.
bool LabelsFollowChart()
  {
   static double s_max=0,s_min=0; static long s_first=-1,s_w=0,s_h=0;
   double mx=ChartGetDouble(0,CHART_PRICE_MAX,0), mn=ChartGetDouble(0,CHART_PRICE_MIN,0);
   long fv=ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR), w=ChartGetInteger(0,CHART_WIDTH_IN_PIXELS), h=ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
   if(mx==s_max && mn==s_min && fv==s_first && w==s_w && h==s_h) return false;
   s_max=mx; s_min=mn; s_first=fv; s_w=w; s_h=h;
   RefreshLabels();
   return true;
  }

//==================================================================
//  PRICE ALERTS  (v8.99, 17 Oct 2026)
//==================================================================
// Nestor: "for the live chart i might want to be able to set alarms like in tradingview when a certain price has been
// reached", "these alarms will have to be sent as nudges so i also get them on my phone". Session Terminal keeps the
// member's alerts; this EA reads the active ones for its chart's symbol (st_ea_poll since 9.00, by the sync token - every minute
// while the member has any alert, every 5 minutes otherwise, and only while the market moves) and checks every tick.
// When the bid reaches one it tells live-trade (through the live queue, so a blip is retried), which marks it fired and
// pushes it to the phone. Whichever terminal reports first wins; a second report finds it already fired. Nothing from a
// Follow account: the Lead's terminal watches the same prices.
// v9.05 (Nestor, 19 Oct 2026: alerts on any drawing - "build all the tradingview suggestions!"): besides a level, an alert can
// be a sloping line (a trend line, a ray: its level now and its slope per second, so it is followed tick by tick between the
// reads, which work its level out afresh every minute) or a zone (a rectangle, a parallel channel: its bottom and top now, the
// same slope, and whether it rings when price ENTERS it, LEAVES it, or either). A zone's first price here only says where price
// is; it rings on the change after that, never on where price already was. EAs before 9.05 read the first three fields: a
// sloping line at its level of that minute, and a zone not at all (its price is 0).
#define AL_MAX 50
string g_alId[]; double g_alPx[]; int g_alDir[]; int g_alN=0;
int    g_alK[];                // 0 a level, 1 a sloping line, 2 a zone (v9.05)
double g_alHi[];               // a zone's top (g_alPx is its bottom)
double g_alSl[];               // price per second (a sloping line, a channel)
int    g_alMode[];             // a zone: 1 enter, 2 exit, 3 either
int    g_alIn[];               // a zone: -1 not judged yet, 0 price outside, 1 inside
double g_alPrev[];             // a zone: the bid before (a jump right through it)
uint   g_alRecv=0;             // GetTickCount() when the levels were read
string g_alDone[];             // reported this session: never twice
void AlertSize(int n);         // v9.05: every alert array to n (defined below the poll)
uint   g_alAt=0;               // GetTickCount() of the last read
bool   g_alAny=false;          // the member has an active alert on some symbol
bool   g_alOff=false;          // MT5 does not allow the address: stop until the EA restarts
// v9.00 (Nestor, 17 Oct 2026: "Tick volume from the EA, but the EA should only send the information about the P/D zone
// selected so it shouldnt take up that much space?"): every candle sent now carries its tick volume, and candles stored
// before that get it only when a volume profile in Practice Replay needs them - the app asks, the same poll as the
// alerts (st_ea_poll) hands the ask to a terminal that sends that symbol, and VolServe sends those candles again.
#define VQ_MAX 8
string g_vqId[]; string g_vqSym[]; int g_vqTf[]; long g_vqFrom[]; long g_vqTo[]; int g_vqPos[]; int g_vqFail[]; int g_vqN=0;
uint   g_vqSeen=0;             // GetTickCount() of the last ask: poll every minute for a while after one
void VolTake(string lst);      // defined below the poll

string AlertRead()
  {
   int p=StringFind(InpLiveURL,"/functions/");
   if(p<0) return "";
   string url=StringSubstr(InpLiveURL,0,p)+"/rest/v1/rpc/st_ea_poll";   // v9.00: the alerts and the volume asks in one read
   string syms=_Symbol;                                                    // this chart's symbol first (its alerts), then the ones it sends
   for(int i=0;i<g_hbSymN && StringLen(syms)<400;i++) if(g_hbSym[i]!=_Symbol) syms+=","+g_hbSym[i];
   string body=StringFormat("{\"p_token\":\"%s\",\"p_syms\":\"%s\",\"p_login\":\"%I64d\"}",g_syncTokenEff,syms,AccountInfoInteger(ACCOUNT_LOGIN));   // v9.07: + the account
   char post[]; StringToCharArray(body,post,0,StringLen(body),CP_UTF8);
   char res[]; string rh;
   string hdr="Content-Type: application/json\r\napikey: "+SYNC_KEY+"\r\n";
   ResetLastError();
   int code=WebRequest("POST",url,hdr,1500,post,res,rh);
   if(code==-1 && GetLastError()==4060)
     {
      g_alOff=true;
      PrintFormat("Price alerts: '%s' is not allowed. Add the whole address (https://...supabase.co) under Tools > Options > Expert Advisors > Allow WebRequest.",url);
     }
   if(code!=200) return "";
   return CharArrayToString(res,0,WHOLE_ARRAY,CP_UTF8);
  }
bool AlertDone(string id){ for(int i=0;i<ArraySize(g_alDone);i++) if(g_alDone[i]==id) return true; return false; }
// The answer: "<1 if the member has any active alert>|<id>,<price>,<direction>;..." (a JSON string, so in quotes).
void AlertPoll()
  {
   if(g_alOff || StringLen(g_syncTokenEff)==0 || g_copyRole==CR_FOLLOW || MQLInfoInteger(MQL_TESTER)!=0) return;
   uint now=GetTickCount();
   bool moving=(g_lastTickMs!=0 && now-g_lastTickMs<120000);
   // v9.00: also while the market is shut (every 10 minutes) - practice happens at weekends too - and every minute for
   // 15 minutes after a volume ask, so the next zone looked at is served quickly
   bool hot=(g_vqN>0 || (g_vqSeen!=0 && now-g_vqSeen<900000));
   uint every=((g_alAny && moving) || hot) ? 60000 : (moving ? 300000 : 600000);
   if(g_alAt!=0 && now-g_alAt<every) return;
   g_alAt=now;
   string r=AlertRead();
   if(StringLen(r)==0) return;                               // a failed read keeps what we had
   StringReplace(r,"\"",""); StringTrimLeft(r); StringTrimRight(r);
   if(r=="null"){ g_alN=0; g_alAny=false; return; }          // the token is not a member's (or the plan ran out)
   int hash=StringFind(r,"#");                               // v9.00: '<alerts>#<volume asks>'
   if(hash>=0){ VolTake(StringSubstr(r,hash+1)); r=StringSubstr(r,0,hash); }
   int bar=StringFind(r,"|"); if(bar<0) return;
   g_alAny=(StringSubstr(r,0,bar)=="1");
   string lst=StringSubstr(r,bar+1);
   string items[];
   int n=(StringLen(lst)>0) ? StringSplit(lst,';',items) : 0;
   // a direction (a zone: inside or out) already judged on this terminal is kept for an alert that is still there
   string oId[]; int oDir[]; int oIn[]; double oPrev[]; int on=g_alN; ArrayResize(oId,on); ArrayResize(oDir,on); ArrayResize(oIn,on); ArrayResize(oPrev,on);
   for(int i=0;i<on;i++){ oId[i]=g_alId[i]; oDir[i]=g_alDir[i]; oIn[i]=g_alIn[i]; oPrev[i]=g_alPrev[i]; }
   g_alN=0; AlertSize(0);
   for(int i=0;i<n && g_alN<AL_MAX;i++)
     {
      string f[];
      int nf=StringSplit(items[i],',',f);
      if(nf<3 || AlertDone(f[0])) continue;
      double px=StringToDouble(f[1]); int dir=(int)StringToInteger(f[2]);
      int kind=0, mode=3; double hi=0, sl=0;
      if(nf>=8 && f[3]=="Z")                                   // v9.05: a zone - its bottom and top now, enter / exit / either, its slope
        {
         kind=2; px=StringToDouble(f[4]); hi=StringToDouble(f[5]); mode=(int)StringToInteger(f[6]); sl=StringToDouble(f[7]);
         if(hi<px){ double t=px; px=hi; hi=t; }
         if(mode<1 || mode>3) mode=3;
        }
      else if(nf>=5 && f[3]=="S"){ kind=1; sl=StringToDouble(f[4]); }   // v9.05: a sloping line - its level now and its slope
      if(px<=0) continue;
      int inside=-1; double prev=0;
      for(int k=0;k<on;k++) if(oId[k]==f[0]){ if(dir==0) dir=oDir[k]; inside=oIn[k]; prev=oPrev[k]; }
      AlertSize(g_alN+1);
      g_alId[g_alN]=f[0]; g_alPx[g_alN]=px; g_alDir[g_alN]=dir; g_alK[g_alN]=kind; g_alHi[g_alN]=hi; g_alSl[g_alN]=sl;
      g_alMode[g_alN]=mode; g_alIn[g_alN]=inside; g_alPrev[g_alN]=prev; g_alN++;
     }
   g_alRecv=GetTickCount();
  }
void AlertSize(int n)
  {
   ArrayResize(g_alId,n); ArrayResize(g_alPx,n); ArrayResize(g_alDir,n); ArrayResize(g_alK,n); ArrayResize(g_alHi,n);
   ArrayResize(g_alSl,n); ArrayResize(g_alMode,n); ArrayResize(g_alIn,n); ArrayResize(g_alPrev,n);
  }
// v9.00: 'id,symbol,tf,from,to;...' (tf in minutes, times unix UTC): queued, sent by VolServe
void VolTake(string lst)
  {
   if(StringLen(lst)==0) return;
   string items[]; int n=StringSplit(lst,';',items);
   for(int i=0;i<n && g_vqN<VQ_MAX;i++)
     {
      string f[];
      if(StringSplit(items[i],',',f)<5) continue;
      int tf=(int)StringToInteger(f[2]); long a=StringToInteger(f[3]), b=StringToInteger(f[4]);
      if(tf<=0 || a<=0 || b<a) continue;
      ArrayResize(g_vqId,g_vqN+1); ArrayResize(g_vqSym,g_vqN+1); ArrayResize(g_vqTf,g_vqN+1); ArrayResize(g_vqFrom,g_vqN+1);
      ArrayResize(g_vqTo,g_vqN+1); ArrayResize(g_vqPos,g_vqN+1); ArrayResize(g_vqFail,g_vqN+1);
      g_vqId[g_vqN]=f[0]; g_vqSym[g_vqN]=f[1]; g_vqTf[g_vqN]=tf; g_vqFrom[g_vqN]=a; g_vqTo[g_vqN]=b; g_vqPos[g_vqN]=0; g_vqFail[g_vqN]=0; g_vqN++;
      g_vqSeen=GetTickCount();
     }
  }
// v9.07: "no candles here for that ask" - the server hands it to the member's next MT5 and the chart says why
void VolNone(string id,int maxbars)
  {
   int p=StringFind(InpLiveURL,"/functions/");
   if(p<0 || StringLen(id)==0) return;
   string url=StringSubstr(InpLiveURL,0,p)+"/rest/v1/rpc/st_ea_vol_none";
   string body=StringFormat("{\"p_token\":\"%s\",\"p_id\":%s,\"p_maxbars\":%d}",g_syncTokenEff,id,maxbars);
   char post[]; StringToCharArray(body,post,0,StringLen(body),CP_UTF8);
   char res[]; string rh;
   string hdr="Content-Type: application/json\r\napikey: "+SYNC_KEY+"\r\n";
   ResetLastError();
   WebRequest("POST",url,hdr,1500,post,res,rh);
  }
void VolDrop()
  {
   for(int k=1;k<g_vqN;k++){ g_vqId[k-1]=g_vqId[k]; g_vqSym[k-1]=g_vqSym[k]; g_vqTf[k-1]=g_vqTf[k]; g_vqFrom[k-1]=g_vqFrom[k]; g_vqTo[k-1]=g_vqTo[k]; g_vqPos[k-1]=g_vqPos[k]; g_vqFail[k-1]=g_vqFail[k]; }
   g_vqN--;
   ArrayResize(g_vqId,g_vqN); ArrayResize(g_vqSym,g_vqN); ArrayResize(g_vqTf,g_vqN); ArrayResize(g_vqFrom,g_vqN); ArrayResize(g_vqTo,g_vqN); ArrayResize(g_vqPos,g_vqN); ArrayResize(g_vqFail,g_vqN);
  }
// One POST (up to CE_BATCH candles) of the oldest ask, at most every 2 seconds, and never while a trade or order is open:
// each POST blocks the EA's one thread for up to 5 seconds, as the deep history does (HB_Step).
void VolServe()
  {
   if(g_vqN==0 || StringLen(g_syncTokenEff)==0 || MQLInfoInteger(MQL_TESTER)!=0) return;
   if(PositionsTotal()>0 || OrdersTotal()>0) return;
   static uint s_at=0; uint now=GetTickCount();
   if(s_at!=0 && now-s_at<2000) return;
   s_at=now;
   int ti=-1; for(int k=0;k<6;k++) if(CE_TF_MIN[k]==g_vqTf[0]) ti=k;
   string sym=g_vqSym[0];
   if(ti<0 || !SymbolSelect(sym,true)){ VolDrop(); return; }
   // the ask is in UTC, MT5 counts server time; an hour and two candles either side covers a clock change
   long pad=3600+2*60*(long)CE_TF_MIN[ti];
   datetime a=(datetime)(g_vqFrom[0]+SrvOffAt((datetime)g_vqFrom[0])-pad), b=(datetime)(g_vqTo[0]+SrvOffAt((datetime)g_vqTo[0])+pad);
   MqlRates r[];
   int n=CopyRates(sym,CE_TF_PER[ti],a,b,r);
   if(n<=0)
     {
      // v9.07 (Nestor, 20 Oct 2026: "the volumen tool from the indicator stays empty if i go back a few month in time"):
      // MT5 may still be fetching that history from the broker - ask again for about 30 s before giving up; then tell
      // Session Terminal, so another of the member's MT5s gets the ask and the chart says why instead of waiting
      if(SeriesInfoInteger(sym,CE_TF_PER[ti],SERIES_SYNCHRONIZED)==0 && ++g_vqFail[0]<15) return;
      int mb=(int)TerminalInfoInteger(TERMINAL_MAXBARS);
      PrintFormat("Volume profile: %s has no %d-minute candles here for that zone - this MT5 keeps %d bars a chart (Tools > Options > Charts > Max bars in chart: Unlimited, then restart MT5, reaches a year back).",sym,CE_TF_MIN[ti],mb);
      VolNone(g_vqId[0],mb);
      VolDrop(); return;
     }
   int from=g_vqPos[0], to=MathMin(n,from+CE_BATCH);
   if(from>=n){ VolDrop(); return; }
   if(!HB_Post(sym,ti,r,from,to)){ if(++g_vqFail[0]>=5) VolDrop(); return; }
   g_vqPos[0]=to;
   if(to>=n){ PrintFormat("Volume profile: %s %d-minute, %d candles sent again with their volume (a zone in Practice Replay).",sym,CE_TF_MIN[ti],n); VolDrop(); }
  }
// Every tick: has the bid reached one? An alert set without a direction takes it from the first price seen here (above
// the bid: price has to rise to it; below: fall). v9.05: a sloping line's level moves on by its slope since the read; a zone
// rings when price comes into it or leaves it (as it asks), judged against where the last price was.
void AlertCheck()
  {
   if(g_alN==0) return;
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   if(bid<=0) return;
   double dt=(double)(uint)(GetTickCount()-g_alRecv)/1000.0;   // seconds since the levels were read
   for(int i=g_alN-1;i>=0;i--)
     {
      double lv=g_alPx[i]+g_alSl[i]*dt;
      string zx="";
      if(g_alK[i]==2)
        {
         double lo=lv, hi=g_alHi[i]+g_alSl[i]*dt;
         bool inside=(bid>=lo && bid<=hi);
         if(g_alIn[i]<0){ g_alIn[i]=inside ? 1 : 0; g_alPrev[i]=bid; continue; }   // the first price: only where it is
         double pv=g_alPrev[i]; g_alPrev[i]=bid;
         bool was=(g_alIn[i]==1);
         bool through=(!was && !inside && ((pv<lo && bid>hi) || (pv>hi && bid<lo)));   // jumped right across it in one tick
         g_alIn[i]=inside ? 1 : 0;
         bool wIn=(g_alMode[i]!=2), wOut=(g_alMode[i]!=1);
         if(!was && (inside || through) && wIn) zx="in";
         else if(((was && !inside) || through) && wOut) zx="out";
         if(zx=="") continue;
        }
      else
        {
         if(g_alDir[i]==0){ g_alDir[i]=(lv>=bid) ? 1 : -1; continue; }
         bool hit=(g_alDir[i]>0 && bid>=lv) || (g_alDir[i]<0 && bid<=lv);
         if(!hit) continue;
        }
      LiveEnqueue(StringFormat("{\"event\":\"alert\",\"token\":\"%s\",\"id\":\"%s\",\"px\":%s,\"symbol\":\"%s\",\"login\":\"%I64d\"%s}",
                               g_syncTokenEff,g_alId[i],DoubleToString(bid,_Digits),_Symbol,AccountInfoInteger(ACCOUNT_LOGIN),(zx=="") ? "" : ",\"zx\":\""+zx+"\""));
      int d=ArraySize(g_alDone); ArrayResize(g_alDone,d+1); g_alDone[d]=g_alId[i];
      if(g_alK[i]==2) PrintFormat("Price alert: %s %s your zone %s-%s - sent to Session Terminal.",_Symbol,(zx=="in") ? "entered" : "left",DoubleToString(lv,_Digits),DoubleToString(g_alHi[i]+g_alSl[i]*dt,_Digits));
      else PrintFormat("Price alert: %s reached %s - sent to Session Terminal.",_Symbol,DoubleToString(lv,_Digits));
      for(int k=i+1;k<g_alN;k++)
        {
         g_alId[k-1]=g_alId[k]; g_alPx[k-1]=g_alPx[k]; g_alDir[k-1]=g_alDir[k]; g_alK[k-1]=g_alK[k]; g_alHi[k-1]=g_alHi[k];
         g_alSl[k-1]=g_alSl[k]; g_alMode[k-1]=g_alMode[k]; g_alIn[k-1]=g_alIn[k]; g_alPrev[k-1]=g_alPrev[k];
        }
      g_alN--; AlertSize(g_alN);
     }
  }

void OnTimer()
  {
   // v8.85: the timer runs every 25 ms for the copier; the labels still follow the chart every 100 ms
   // (cheap - a few property reads, and only repositions when the view actually moved).
   static uint s_lblTick=0;
   if((++s_lblTick)%4==0 && LabelsFollowChart()) ChartRedraw();
   // v8.80 trade copier; v8.85 40x a second, so a copy lands a moment after the lead's trade.
   // v9.08: nothing from a copy standing aside for the MT5 VPS - v9.09: except a Lead's copier: it only writes the Lead's trades to a file on
   // this PC, for Follow accounts in other MT5s here, which the VPS copy can't reach (the copier works between MT5s on one computer)
   if(!g_aside || g_copyRole==CR_LEAD) CopierTick();
   LwService();                             // v8.98: the live line to Session Terminal (keeps it, heartbeats, streams while watched; shut while aside)
   // Everything below is once-a-second work, exactly as before the timer went to 100ms.
   static uint s_lastSec=0;
   uint _nowMs=GetTickCount();
   if(s_lastSec!=0 && _nowMs-s_lastSec<1000) return;
   s_lastSec=_nowMs;
   static uint s_whyGc=0; if(s_whyGc==0 || _nowMs-s_whyGc>3600000){ s_whyGc=_nowMs; GlobalVariablesDeleteAll("MMC_WHY_",TimeLocal()-6*3600); GlobalVariablesDeleteAll("MMC_RPT_",TimeLocal()-48*3600); }   // v9.18: old close reasons
   KeepTick();                              // v9.27: MT5 never drops the EA's own saved values
   AsideTick(false);                        // v9.08: the VPS copy reports; any other copy asks whether to stand aside
   if(g_aside){ CpRoleSync(); DrawInfoReadout(); AccountLabel(false); if(g_flashMsg!="" && GetTickCount64()>=g_flashUntil) DrawHint(); ChartRedraw(); return; }   // v9.10: + CpRoleSync
   if(SyncPositionLines()) ChartRedraw();   // v8.87: a stop / target moved outside the EA, in a quiet market or with the EA off
   LiveBarsAll();                           // v8.89: the live chart's candles, as the trade's timeframe starts a new one (before the tick that shows it)
   LiveTickAll();                           // v8.88: the open trade's running result for Session Terminal (every 2 s at most since v8.90)
   SpreadLogSample();   // cheap, and must run whether or not a position is open
   // HEARTBEAT. A wedged EA logs nothing at all, which is what made 2026-08-20 so hard to read:
   // frozen chart objects and a silent log look identical to "someone turned it off". One line a
   // minute naming the last stage OnTick completed turns the next freeze into a one-glance
   // diagnosis - the last heartbeat says where it stopped.
   static datetime s_hbAt=0;
   if(TimeCurrent()-s_hbAt>=60)
     {
      s_hbAt=TimeCurrent();
      PrintFormat("MM alive | stage=%s active=%d exec=%d beArmed=%d spread=%.1f",
                  g_lastStage, (int)g_active, (int)g_execMode, (int)g_beArmed,
                  (g_pip>0)?(SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID))/g_pip:0.0);
     }
   DrawInfoReadout();
   AccountLabel(false);   // v8.85: rebuilds the panel only when the account's name, size or role changed
   if(g_flashMsg!="" && GetTickCount64()>=g_flashUntil) DrawHint();   // a message's 6 seconds are up
   DailyLimitTick();   // auto-off at the cap, and auto-on again on the new day
   RulesTick();        // v9.15: the order rules - locks, and a trade opened elsewhere while locked
   FolTick();          // v9.18: a Follow - anything not copied from the Lead is closed
   AimTick();          // v9.16: a typed target reached in a quiet market
   if(g_ceInitDue && (LwJoined() || g_lwOff || GetTickCount()-g_eaStartMs>=20000)){ g_ceInitDue=false; CE_CatchupOnce(); CE_Sweep(); }   // v9.15: Trade Replay's exports after the live line
   bool _connNow=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   if(g_syncCatchupPending){ g_syncCatchupPending=false; SyncCatchUp(); g_syncCatchAt=TimeCurrent(); }
   else if(_connNow && !g_wasConnected){ SyncCatchUp(); g_syncCatchAt=TimeCurrent(); }        // v4.5: broker reconnect / wake-from-sleep -> scan immediately
   else if(TimeCurrent()-g_syncCatchAt>=180){ g_syncCatchAt=TimeCurrent(); SyncCatchUp(); }    // v4.5: ...and every 3 min as a backstop
   g_wasConnected=_connNow;
   SyncFlush(3);
   BalFlush(2);
   if(TimeCurrent()-g_liveReAt>=20){ g_liveReAt=TimeCurrent(); LiveReannounceOpen(); }   // v4.3: keep open trades on the live feed
   OrdTick();            // v9.26: pending orders placed, moved, cancelled or expired
   LiveSettingsTick();   // v8.6: your EA settings -> Session Terminal, when they change
   AlertPoll();          // v8.99: the member's price alerts for this symbol (every minute while there are any, else every 5)
   VolServe();           // v9.00: candles a volume profile asked for, again with their volume
   LiveFlush(3);
   // v8.71: deep replay history while the market is shut (weekends, holidays). No ticks means
   // OnTick - where it normally runs, once per M1 bar - never fires, and a closed market with
   // nothing open is the best time for it. Real time (GetTickCount), since TimeCurrent() stops.
   static uint s_hbTimerMs=0;
   if(GetTickCount()-g_lastTickMs>120000 && GetTickCount()-s_hbTimerMs>=60000)
     {
      s_hbTimerMs=GetTickCount();
      g_ceWorked=false;              // no trade export can be running: that needs ticks too
      HB_Step(6);
     }
   ChartRedraw();
  }

// Snap a freshly-filled position's SL/TP to the EXACT requested pip distances, measured
// from the broker's real open price. The order goes out with SL/TP worked out from the
// click-time quote; a market order fills a moment later on the opposite side of the spread,
// so from the fill the stop is one spread too wide and the target one spread too near
// (the 4.2 / 19.8 seen on a 4 / 20 request). This corrects both to the exact distance.
void AnchorFillSLTP(ulong posId)
  {
   if(g_reqSLpips<=0 || g_pip<=0) return;
   if(!PositionSelectByTicket(posId)) return;
   double realOpen=PositionGetDouble(POSITION_PRICE_OPEN);
   double curSL   =PositionGetDouble(POSITION_SL);
   double curTP   =PositionGetDouble(POSITION_TP);
   if(realOpen<=0) return;
   double tol=g_pip*0.05;
   // The TARGET is a distance you typed; the STOP is a level you picked off the chart. Only the
   // target follows the fill. This function used to re-anchor both, which moved the stop 0.2-0.3
   // pips TOWARDS price on every slipped fill - a buy filled higher had its stop dragged up into
   // the structure it was deliberately placed beyond, where the wick that would have missed it
   // now takes it out. A slightly wrong risk costs a fraction of an R; a stop moved into the
   // noise costs the whole trade.
   //
   // v7.2 applied this rule to the inline block in PlaceTrade and missed THIS function, which is
   // the one a market fill actually calls - so the behaviour survived the fix. The two now agree.
   // The stop may only ever move AWAY from price, never towards it.
   //   filled against you   - restoring the planned distance would drag the stop TOWARDS price,
   //                          inside the level it was deliberately placed beyond. Refused: the
   //                          drawn stop stands and the trade risks a little more than planned.
   //   filled in your favour - restoring it pushes the stop FURTHER from price, deeper beyond
   //                          the structure rather than into it. Allowed: nothing about the
   //                          level is compromised by more room, and the risk you sized for is
   //                          preserved rather than quietly shrinking.
   // The target is a distance you typed, so it always follows the fill.
   // The whole trade moves with the fill: the stop sits exactly the requested distance from
   // wherever the broker filled, in both directions. So the pips and the money are exact on every
   // trade, and the slip is absorbed entirely by where the stop lands relative to the structure -
   // 0.2 BEYOND the drawn level on a favourable fill, 0.2 INSIDE it on an adverse one.
   //
   // This is v7.2's rule. The rule was never the problem; InpSlippage was. It converts every pip
   // of slip directly into a pip of structure, and the old fixed 30 point tolerance let that reach
   // 3 pips on a 3 pip stop - which would have left the stop at the price the button was pressed
   // at. The proportional tolerance caps it at 20% of the stop, so the worst case is now 0.6 pips
   // of structure on any instrument.
   //
   // It also treats both TP modes identically, which the alternatives did not: because the stop
   // always ends up at the requested distance, a pip user and an R user each get exactly their
   // planned risk and exactly their planned ratio. Nothing here needs to know which they use.
   double wantSL=NormalizeDouble(realOpen-g_reqDir*g_reqSLpips*g_pip,g_digits);
   // Max SL as a post-fill ceiling. Under the rule above this can no longer fire: the distance
   // is capped at the REQUESTED one, and the drag and sizing clamps already hold that at or below
   // Max SL. Kept as a safety net rather than deleted - it costs nothing and guards the stop rule
   // changing again, which it has done more than once.
   if(g_maxSL>0)
     {
      double maxDist=g_maxSL*g_pip;
      if(MathAbs(realOpen-wantSL)>maxDist+tol)
         wantSL=NormalizeDouble(realOpen-g_reqDir*maxDist,g_digits);
     }
   // R targets measure R from the stop that is ACTUALLY there, not the one requested, since the
   // two can now differ by the slip. Pip targets are unchanged.
   double slNow=MathAbs(realOpen-wantSL);
   double wantTP=curTP, aim=0.0;
   if(g_reqTPpips>0)
     {
      double d2=(g_tpMode==TP_BY_RR) ? (g_tpVal[0]*slNow) : (g_reqTPpips*g_pip);
      aim=NormalizeDouble(realOpen+g_reqDir*d2,g_digits);         // v9.16: the aimed target, from the real fill - the EA closes there
      GlobalVariableSet(AimKey(posId),aim);
      wantTP=NormalizeDouble(aim+g_reqDir*AimNetPx(),g_digits);    // ...MT5's TP at the trigger (v9.17)
     }
   bool needSL=(MathAbs(wantSL-curSL)>tol);
   bool needTP=(g_reqTPpips>0 && MathAbs(wantTP-curTP)>tol);
   if(!needSL && !needTP)
     {
      Print("MTM re-anchor (on fill): open=",DoubleToString(realOpen,g_digits),
            " already exact - SL=",DoubleToString(curSL,g_digits)," TP=",DoubleToString(curTP,g_digits),", no change.");
      return;
     }
   double stopLvl=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*g_point;
   double cmp=(g_reqDir>0)?SymbolInfoDouble(_Symbol,SYMBOL_BID):SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   bool okSL=(stopLvl<=0)||(MathAbs(cmp-wantSL)>=stopLvl);
   bool okTP=(g_reqTPpips<=0)||(stopLvl<=0)||(MathAbs(cmp-wantTP)>=stopLvl);
   if(okSL && okTP)
     {
      bool okMod=trade.PositionModify(posId,wantSL,wantTP);
      if(okMod && g_reqTPpips>0) AimSetB(posId,wantTP);   // v9.17: the TP the EA set
      Print("MTM re-anchor (on fill): open=",DoubleToString(realOpen,g_digits),
            "  SL ",DoubleToString(curSL,g_digits),"->",DoubleToString(wantSL,g_digits),
            " (",DoubleToString(MathAbs(realOpen-wantSL)/g_pip,1)," pips)  TP ",DoubleToString(curTP,g_digits),"->",DoubleToString(wantTP,g_digits),
            " (",DoubleToString(MathAbs(realOpen-wantTP)/g_pip,1)," pips; aimed at ",DoubleToString(aim,g_digits),", ",DoubleToString(aim>0?MathAbs(realOpen-aim)/g_pip:0.0,1)," pips)  modify=",(okMod?"OK":"FAILED")," ret=",(int)trade.ResultRetcode());
      // v4.4: snap the EA's on-chart SL/TP lines onto the re-anchored broker prices. The manage
      // SL line is only positioned when first created (so a drag isn't fought every tick), so the
      // fill/anchor race could leave the visual line a hair off the real stop. This one-time snap
      // lands the EA's SL/TP line exactly on the broker's line the moment the trade fills.
      if(okMod)
        {
         // v9.04: R is the anchored stop. A tick between the fill and this re-anchor stamped the stop BEFORE it (19 Oct 2026: a
         // 4-pip trade stamped at 4.7 pips, so its R, its TP in R and every R-based step were 15% off). Only at the fill - a later
         // manual drag still never re-stamps.
         if(wantSL>0) GlobalVariableSet(RiskKey(posId),MathAbs(realOpen-wantSL));
         if(ObjectFind(0,LN_MSL)>=0){ ObjectSetDouble(0,LN_MSL,OBJPROP_PRICE,wantSL); SetLineText(TX_SL,wantSL,"SL",COL_LINE_SL); }
         if(g_reqTPpips>0){ string _tp0=LN_TP+"0"; if(ObjectFind(0,_tp0)>=0){ ObjectSetDouble(0,_tp0,OBJPROP_PRICE,aim); SetLineText(TX_TP,aim,"TP",COL_LINE_TP); } }   // v9.16: the line on the aim
         ChartRedraw();
        }
     }
   else
      Print("MTM re-anchor (on fill) BLOCKED by broker min stop distance (",DoubleToString(stopLvl/g_pip,1),
            " pips): wanted SL=",DoubleToString(wantSL,g_digits)," TP=",DoubleToString(wantTP,g_digits),
            " - the broker will not allow a stop this tight.");

  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(g_aside) return;   // v9.08: the MT5 VPS copy of this EA syncs, counts and copies this account's trades
   if(g_copyRole==CR_LEAD) CopyLeadTick();   // v8.80: tell the follow accounts at once, not on the next timer
   if(trans.type==TRADE_TRANSACTION_POSITION && SyncPositionLines()) ChartRedraw();   // v8.87: stop / target changed anywhere
   if(DayCapSym()>0 && trans.type==TRADE_TRANSACTION_DEAL_ADD){ ulong _dk=trans.deal; if(_dk!=0 && HistoryDealSelect(_dk) && (long)HistoryDealGetInteger(_dk,DEAL_ENTRY)==DEAL_ENTRY_IN){ RefreshDayCount(); if(g_tradesToday>=g_maxTradesDay && g_active){ g_active=false; g_execMode=false; g_pausedByLimit=true; ClearEntryLines(); UpdateManageLine(); BuildPanel(); SaveState(); } } }
   // On-fill SL/TP re-anchor: snap the just-filled position's stop/target to the exact
   // requested pip distances from the REAL open price. Must run BEFORE the sync-token
   // early-return below, so it works whether or not Session Terminal sync is configured.
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD && g_anchorPending)
     {
      ulong _adk=trans.deal;
      if(_adk!=0 && HistoryDealSelect(_adk)
         && HistoryDealGetInteger(_adk,DEAL_ENTRY)==DEAL_ENTRY_IN
         && HistoryDealGetInteger(_adk,DEAL_MAGIC)==InpMagic)
        {
         AnchorFillSLTP((ulong)HistoryDealGetInteger(_adk,DEAL_POSITION_ID));
         g_anchorPending=false;
        }
     }
   // v9.17: a take profit MT5 filled (its TP sits at the EA's trigger): how far short of the TP it filled is learnt for this symbol, as
   // the EA's own closes are - and an EA close that lost the race is forgotten
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD && trans.deal!=0 && g_pip>0 && HistoryDealSelect(trans.deal)
      && HistoryDealGetString(trans.deal,DEAL_SYMBOL)==_Symbol && HistoryDealGetInteger(trans.deal,DEAL_REASON)==DEAL_REASON_TP)
     {
      long _te=HistoryDealGetInteger(trans.deal,DEAL_ENTRY);
      ulong _tpid=(ulong)HistoryDealGetInteger(trans.deal,DEAL_POSITION_ID);
      if(_te==DEAL_ENTRY_OUT || _te==DEAL_ENTRY_OUT_BY)
        {
         double _tpx=HistoryDealGetDouble(trans.deal,DEAL_PRICE), _ttp=HistoryDealGetDouble(trans.deal,DEAL_TP);
         if(_ttp<=0 && GlobalVariableCheck(AimBKey(_tpid))) _ttp=GlobalVariableGet(AimBKey(_tpid));
         if(_tpx>0 && _ttp>0)
           {
            double _tsh=((HistoryDealGetInteger(trans.deal,DEAL_TYPE)==DEAL_TYPE_SELL) ? _ttp-_tpx : _tpx-_ttp)/g_pip;
            AimLearn(_Symbol,_tsh);
            Print("Session Terminal: target closed by MT5's TP at ",DoubleToString(_tpx,g_digits)," (TP ",DoubleToString(_ttp,g_digits),", ",DoubleToString(_tsh,1),
                  " pips short) - next trigger ",DoubleToString(AimSlip(_Symbol),1)," pips past the aim");
           }
         if(g_aimClosing==_tpid){ g_aimClosing=0; g_aimPx=0.0; }
         GlobalVariableDel(AimBKey(_tpid));
        }
     }
   if(StringLen(g_syncTokenEff)==0) return;
   if(trans.type==TRADE_TRANSACTION_POSITION){ LiveCheckBE(trans.position); return; }   // v8.86: stop / target changed
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD) return;
   ulong dealTicket=trans.deal;
   if(dealTicket==0 || !HistoryDealSelect(dealTicket)) return;
   long  de   =HistoryDealGetInteger(dealTicket,DEAL_ENTRY);
   long  mg   =HistoryDealGetInteger(dealTicket,DEAL_MAGIC);
   ulong posId=(ulong)HistoryDealGetInteger(dealTicket,DEAL_POSITION_ID);

   // Live status: any entry -> "open" event (long/short). Fires for every trade so the
   // live session counter reflects everything you open, EA or manual.
   if(de==DEAL_ENTRY_IN)
     {
      long   dtype=HistoryDealGetInteger(dealTicket,DEAL_TYPE);
      string dir  =(dtype==DEAL_TYPE_BUY)?"long":"short";
      string sym  =HistoryDealGetString(dealTicket,DEAL_SYMBOL);
      // v8.6: size + risk. The stop may not be on the position yet (it is re-anchored from the real
      // fill just after), so a trade the EA placed falls back to the risk it was sized for.
      double _lots=HistoryDealGetDouble(dealTicket,DEAL_VOLUME), _px=HistoryDealGetDouble(dealTicket,DEAL_PRICE), _sl=0.0;
      if(PositionSelectByTicket(posId))
        {
         _sl=PositionGetDouble(POSITION_SL);
         double _pv=PositionGetDouble(POSITION_VOLUME), _po=PositionGetDouble(POSITION_PRICE_OPEN);
         if(_pv>0) _lots=_pv;
         if(_po>0) _px=_po;
        }
      double _plan=(mg==InpMagic && g_pendValid) ? g_pendRisk : 0.0;
      LiveEnqueue(StringFormat("{\"event\":\"open\",\"token\":\"%s\",\"ticket\":%I64u,\"symbol\":\"%s\",\"direction\":\"%s\"%s}",
                               g_syncTokenEff,posId,sym,dir,LiveSizeJson(sym,(dtype==DEAL_TYPE_BUY)?1:-1,_lots,_px,_sl,_plan)));
     }

   // ENTRY of one of our trades: stamp the detail PlaceTrade just computed.
   if(de==DEAL_ENTRY_IN && mg==InpMagic && g_pendValid)
     {
      SyncStampEntry(posId);   // (SL/TP re-anchor already handled above, token-independent)
      g_pendValid=false;
      return;
     }

   // CLOSE (full exit, any source): queue the position for push.
   if(de==DEAL_ENTRY_OUT || de==DEAL_ENTRY_INOUT || de==DEAL_ENTRY_OUT_BY)
     {
      if(PositionSelectByTicket(posId)){ LivePartial(dealTicket,posId); return; }   // not fully closed: a partial (v8.87 alert)
      SyncEnqueue(posId);
      double _lpnl=LivePositionPnl(posId);
      // v8.86: why it closed (stop loss / take profit / by hand / by the EA) and the account, for the trade alerts.
      // v8.87: "pc" when the partial-close ladder took the last of it.
      string _why=(g_pcClosing!=0 && posId==g_pcClosing) ? "pc" : LiveCloseReason(dealTicket);
      if(FolDone(posId)) _why="fol";   // v9.18: closed because this account is a Follow
      { string _sw=WhyGet(posId); if(_sw!="") _why=_sw; }   // v9.18: the reason the closing chart left for all of them
      if(g_pcClosing!=0 && posId==g_pcClosing) g_pcClosing=0;
      if(g_aimClosing!=0 && posId==g_aimClosing)   // v9.16: closed at its aimed target - a take profit
        {
         _why="tp"; g_aimClosing=0;
         double _af=HistoryDealGetDouble(dealTicket,DEAL_PRICE);
         if(g_aimPx>0 && _af>0 && g_pip>0){ AimLearn(_Symbol,g_aimDir*(g_aimPx-_af)/g_pip); Print("Session Terminal: target close filled at ",DoubleToString(_af,g_digits),", next trigger ",DoubleToString(AimSlip(_Symbol),1)," pips past the aim"); }
         g_aimPx=0.0;
        }
      GlobalVariableDel(AimKey(posId)); GlobalVariableDel(AimBKey(posId));
      LiveEnqueue(StringFormat("{\"event\":\"close\",\"token\":\"%s\",\"ticket\":%I64u,\"pnl\":%s,\"reason\":\"%s\",\"login\":\"%I64d\"}",
                               g_syncTokenEff,posId,DoubleToString(_lpnl,2),_why,AccountInfoInteger(ACCOUNT_LOGIN)));
     }
  }

void OnTick()
  {
   g_lastTickMs=GetTickCount();
   if(g_aside){ DrawInfoReadout(); return; }   // v9.08: standing aside - the MT5 VPS copy manages this account's trades
   AlertCheck();                     // v8.99: price alerts from Session Terminal (a few comparisons; sends nothing itself)
   DrawInfoReadout();                // updates spread + countdown labels (no redraw inside)
   SyncTrackMFE();                   // grow favourable-peak for POT BE R-P (runs even when visuals off)

   // Post-mortem sweep, once per M1 bar. The replay reads BARS, so nothing that happens
   // mid-bar can resolve a trade that was unresolved a moment ago - running it per tick
   // would just re-read the same candles.
   static datetime s_pmBar=0;
   datetime curBar=iTime(_Symbol,PERIOD_M1,0);
   if(curBar!=s_pmBar)
     {
      s_pmBar=curBar;
      g_lastStage="pm_sweep";  PM_Sweep();
      g_lastStage="ce_sweep";  if(!g_ceInitDue) CE_Sweep();   // v9.15: not before the live line (the timer runs the first one)
      g_lastStage="hb_step";   HB_Step(g_hbPace);   // v8.7: deep replay history, when nothing is open (v9.19: the server's pace)
     }
   g_lastStage="sweeps_done";
   UpdateBrokerOffset();   // a tick just arrived, so TimeCurrent() is live right now: learn the offset
   // A stale execution preview must never survive into the inactive state. Turning the EA off
   // deletes these lines - but an EA RELOAD (timeframe/symbol switch, terminal restart) leaves
   // the old chart objects behind, and with g_active false this early-return meant nothing ever
   // moved or removed them again: an "SL 4.0 pips" line frozen at yesterday's price, drifting
   // 2-6 pips from the market while its label kept claiming the setting (seen 2026-08-20).
   // Preview lines exist ONLY while the EA is active AND in execution mode - enforced every
   // tick, not just on state changes. RedrawTargets is gated on both flags, so in any other
   // state a leftover line is never redrawn: it freezes at a stale price while its label keeps
   // claiming the configured distance (seen 2026-08-20 - "SL 4.0 pips" sitting 6 pips away).
   if(!(g_active && g_execMode) && (ObjectFind(0,LN_SL)>=0 || ObjectFind(0,LN_ENTRY)>=0))
      HideExecutionLines();
   AimTick();   // v9.16: a typed target reached - closed at market, ON or OFF (as MT5's own TP would)
   if(!g_active){ if(g_pausedByLimit){ MonitorBE(); MonitorTrail(); MonitorPartials(); UpdateManageLine(); } ChartRedraw(); return; }
   g_lastStage="monitor_be"; MonitorBE();
   g_lastStage="monitor_trail"; MonitorTrail();
   g_lastStage="monitor_partials"; MonitorPartials();
   if(g_execMode) RedrawTargets();   // keep market entry / targets fresh
   UpdateManageLine();               // draggable SL / entry / BE for any live position
   g_lastStage="idle";

   // Repaint only when something visibly changed - avoids the per-tick full repaint that
   // makes the SL line/label shimmer while it tracks price at a limit.
   static int    lastSLy = -99999;
   static string lastCD  = "";
   int slY = (ObjectFind(0,LN_SL)>=0) ? PriceToY(LinePrice(LN_SL)) : -88888;
   string cdNow = ObjectGetString(0,PFX+"CD",OBJPROP_TEXT);
   if(slY!=lastSLy || cdNow!=lastCD)
     {
      lastSLy = slY;
      lastCD  = cdNow;
      ChartRedraw();
     }
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(id==CHARTEVENT_MOUSE_WHEEL)
     {
      // v8.80: the wheel over the panel scrolls the panel, a card per notch (the chart holds still -
      // see PanelMouse). Anywhere else it is the chart's, and the line labels follow it.
      int wx=(int)(short)lparam, wy=(int)(short)(lparam>>16);
      if(g_panelOpen && g_scrollMax>0 && OverPanel(wx,wy)){ PanelScrollTo(g_panelScroll+((dparam<0)?1:-1)); return; }
      if(LabelsFollowChart()) ChartRedraw();
      return;
     }
   // ---- Chart panned / zoomed / scrolled: re-pin the line labels ----
   if(id==CHARTEVENT_CHART_CHANGE)
     {
      RefreshLabels();
      AccountLabel(false);   // v8.85: nothing to re-place on a resize any more - cheap no-op unless the account changed
      // If locking is on and the scale got reset (MT5 event, or you double-clicked the
      // axis to re-centre), re-frame. Skipped while Scale Fix is still on, so manual
      // dragging/zooming is never fought and there is no redraw loop.
      if(g_scaleLock && !(bool)ChartGetInteger(0,CHART_SCALEFIX)) ApplyScaleLock();
      // v8.80: a resized chart can change how much of the panel fits
      if(g_panelOpen){ int pv=g_viewH, ps=g_panelScroll; PanelLayout(); if(pv!=g_viewH || ps!=g_panelScroll) BuildPanel(); }
      ChartRedraw();
      return;
     }

   // ---- Mouse move: hover SL + left-click execute ----
   if(id==CHARTEVENT_MOUSE_MOVE)
     {
      // v8.80: the panel's scroll bar, and the chart held still under the panel
      {
         bool _dn=((((int)StringToInteger(sparam))&1)!=0);
         // Record the button as seen, or the next move off the panel with it still held would read as
         // a fresh press and, in execution mode, place a trade.
         if(PanelMouse((int)lparam,(int)dparam,_dn)){ g_prevLeftDown=_dn; return; }
      }
      // Dragging the chart (or a line): labels follow every movement, not just the throttled
      // CHART_CHANGE bursts. Cheap when nothing moved (LabelsFollowChart compares the view first).
      if(((int)StringToInteger(sparam) & 1)!=0){ if(LabelsFollowChart()) ChartRedraw(); }
      if(!g_execMode){ g_prevLeftDown=false; return; }
      int x=(int)lparam, y=(int)dparam;

      // Safety: if the cursor leaves the chart area, disarm execution mode
      // (MT5 reports out-of-bounds coordinates when the mouse exits).
      long cw=ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
      long ch=ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
      if(x<0 || y<0 || x>cw || y>ch)
        {
         g_prevLeftDown=false;
         ToggleExecMode();   // turns it off and clears the lines
         return;
        }

      int state=(int)StringToInteger(sparam);
      bool leftDown=((state & 1)!=0);

      if(OverPanel(x,y)){ g_prevLeftDown=leftDown; return; }

      // hover (no button) -> SL follows the cursor, clamped to [min,max] pips
      if(!leftDown)
        {
         double pr=YToPrice(x,y);
         if(pr>0)
           {
            // reference price the SL distance is measured from
            double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
            double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
            double mid=(ask+bid)/2.0;
            // Decide which side of price the stop sits. Near price (within the min band) the
            // cursor can jitter across the mid line, which would flip the side and make the
            // SL/label glitch - so only change side when the cursor is clearly past the
            // minimum distance from price; otherwise keep the side we already had.
            // ONE reference for both decisions. The side flip used to compare the cursor
            // against live MID while the distance was measured from the ENTRY LINE - two
            // different anchors, so on a pending order whose entry had drifted from price
            // (2026-08-20: entry 8 pips below market) the cursor's side was judged against a
            // price the SL was not measured from, and "mouse above price" still produced an
            // SL below it. Pending orders flip and measure around the entry line; market
            // orders around the live price.
            double anchor=(g_orderKind==OK_MARKET) ? mid
                                                   : (LinePrice(LN_ENTRY)>0?LinePrice(LN_ENTRY):mid);
            int side=g_slSetSide;
            double rawPips=MathAbs(pr-anchor)/g_pip;
            if(rawPips>=g_minSL) side=(pr<anchor)?-1:+1;
            // measure from the price the order will actually fill at on that side
            double ref=(g_orderKind==OK_MARKET) ? (side>0?bid:ask) : anchor;
            double distPips=MathAbs(pr-ref)/g_pip;
            if(distPips<g_minSL) distPips=g_minSL;        // never closer than min
            if(distPips>g_maxSL) distPips=g_maxSL;        // never wider than max
            g_slSetPips=distPips; g_slSetSide=side;       // remember choice
            RedrawTargets();                              // single source: positions line + label
            ChartRedraw();
           }
        }

      // rising edge of left button -> execute, unless starting a line drag
      if(leftDown && !g_prevLeftDown)
        {
         if(!OverDraggableLine(x,y)) PlaceTrade();
        }
      g_prevLeftDown=leftDown;
      return;
     }

   // ---- Hotkeys ----
   if(id==CHARTEVENT_KEYDOWN)
     {
      int key=(int)lparam;

      // Capturing a new execution-mode key from the panel?
      if(g_awaitKey)
        {
         if(key==16 || key==17 || key==18) return;   // ignore Shift/Ctrl/Alt alone
         g_execKey=key;
         string kc=CharToString((uchar)key); StringToUpper(kc);
         g_execKeyChar=kc;
         g_awaitKey=false;
         BuildPanel();
         return;
        }

      if(key==g_execKey)          ToggleExecMode();
      else if(key==InpKeyExecute){ if(g_execMode) PlaceTrade(); }
      else if(key==InpKeyCancel)  CancelPending();
      else if(key==InpKeyClose)   CloseAll();
      else if(key==InpKeyRiskOff) RiskOffHalf();
      // Order-type switch HOTKEY DISABLED (was Backspace=8). It collided with erasing digits in the
      // panel number fields, so a stray Backspace silently flipped MARKET->LIMIT. Switch order type
      // with the panel "Order type" button only. (Left commented, not deleted, so it's easy to restore.)
      // else if(key==InpKeySwitch)  SwitchOrderKind();
      return;
     }

   // ---- Panel buttons ----
   if(id==CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam,PP)==0)
        {
         HandleClick(sparam);
         if(ObjectFind(0,sparam)>=0) ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
         SaveState();              // persist the change immediately
         ChartRedraw();
        }
      return;
     }

   // ---- Edit fields ----
   if(id==CHARTEVENT_OBJECT_ENDEDIT)
     {
      if(StringFind(sparam,PP)==0){ HandleEndEdit(sparam); if(g_execMode) RedrawTargets(); }
      return;
     }

   // ---- Dragging lines ----
   if(id==CHARTEVENT_OBJECT_DRAG)
     {
      if(sparam==LN_MSL)            // live position SL -> modify the open trade
        {
         ModifyPositionsSL(LinePrice(LN_MSL));
         return;
        }
      for(int i=0;i<TS_MAX;i++)     // trailing trigger dragged onto structure
         if(sparam==TsName(i))
           {
            g_tsTrig[i]=LinePrice(TsName(i));
            SetLineText(TsTxt(i),g_tsTrig[i],TsLbl(i),COL_LINE_TS);
            SaveTrailState();
            ChartRedraw();
            return;
           }
      for(int i=0;i<PC_MAX;i++)     // v8.87 partial-close trigger dragged onto structure
         if(sparam==PcName(i))
           {
            g_pcTrig[i]=LinePrice(PcName(i));
            SetLineText(PcTxt(i),g_pcTrig[i],PcLineLbl(i),COL_LINE_PC);
            SavePcState();
            ChartRedraw();
            return;
           }
      if(sparam==LN_BE)             // BE line dragged
        {
         double bp=LinePrice(LN_BE);
         SetLineText(TX_BE,bp,"BE",COL_LINE_BE);
         if(g_beArmed) g_beTrigger=bp;              // live trade: move the trigger
         else if(g_execMode) { RecalcFromDrag(LN_BE); RedrawTargets(); }  // preview: set R
         ChartRedraw();
         return;
        }
      if(sparam==LN_TP+"0")         // TP line dragged
        {
         double tp=LinePrice(LN_TP+"0");
         if(ModifyPositionsTP(tp)) { SetLineText(TX_TP,tp,"TP",COL_LINE_TP); ChartRedraw(); return; } // live trade
         if(g_execMode) { RecalcFromDrag(LN_TP+"0"); RedrawTargets(); ChartRedraw(); }                 // preview
         return;
        }
      if(StringFind(sparam,"MTM_LINE")==0 && g_execMode)   // exec-mode entry
        {
         RecalcFromDrag(sparam);
         RedrawTargets();
         ChartRedraw();
        }
      return;
     }
  }
//+------------------------------------------------------------------+