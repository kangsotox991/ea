//+------------------------------------------------------------------+
//|                                      InstitutionalScalper.mq5     |
//|                       Institutional-Grade Forex Scalping EA        |
//|                       Pure MQL5 - Zero External Dependencies       |
//+------------------------------------------------------------------+
#property copyright "InstitutionalScalper"
#property link      ""
#property version   "1.00"
#property strict
#property description "Multi-engine EMA-pullback scalping EA with HTF bias, ATR SL/TP, partial close, and equity protection."

// ZERO external dependencies: no #include directives. All trade operations
// are implemented directly via the native OrderSend() API.

//====================================================================
// INPUT PARAMETERS - Organized by Group
//====================================================================

//--- Trend Detection (M5)
input group "=== Trend Detection (M5) ==="
input int      InpEmaFast         = 9;        // Fast EMA Period
input int      InpEmaSlow         = 21;       // Slow EMA Period
input int      InpAdxPeriod       = 14;       // ADX Period
input double   InpAdxMin          = 20.0;     // Minimum ADX for trend
input int      InpTrendBars       = 3;        // Bars above/below EMA
input double   InpSlopeMinPoints  = 0.2;      // Min EMA21 slope (points/bar)

//--- Higher Timeframe Filter (H1)
input group "=== HTF Bias Filter (H1) ==="
input bool     InpUseH1Filter     = true;     // Use H1 EMA200 filter as HTF bias (mandatory trend gate)
input int      InpH1EmaPeriod     = 200;      // H1 EMA Period

//--- Entry Signals (executes on selected timeframe)
input group "=== Entry Signals ==="
input ENUM_TIMEFRAMES InpExecutionTF = PERIOD_M5; // Execution timeframe (M1=aggressive, M5=cleaner)
input int      InpRsiPeriod       = 14;       // RSI Period
input double   InpRsiBuyLevel     = 50.0;     // RSI Buy threshold (>= passes)
input double   InpRsiSellLevel    = 50.0;     // RSI Sell threshold (<= passes)
input int      InpRsiCrossLookback = 5;       // RSI cross 50 lookback bars
input double   InpPinWickRatio    = 1.5;      // Pin bar wick/body ratio
input double   InpPullbackAtrMult = 0.7;      // Pullback tolerance around EMA9 (xATR)

//--- Confluence Scoring (multi-strategy confirmation)
input group "=== Confluence Scoring ==="
input int      InpMinConfluenceScore = 5;     // Min total score to enter (~16 max, higher = more selective)
input int      InpScoreTrendEma   = 2;        // Pts for EMA9/21 alignment + slope
input int      InpScoreAdx        = 1;        // Pts for ADX > threshold
input int      InpScoreH1Bias     = 1;        // Pts for H1 EMA200 bias agreement
input int      InpScoreEma50      = 1;        // Pts for EMA50 mid-term bias agreement
input int      InpScorePullback   = 2;        // Pts for pullback into EMA zone
input int      InpScoreRsiLevel   = 1;        // Pts for RSI on right side of 50
input int      InpScoreRsiCross   = 1;        // Pts for RSI crossed 50 recently
input int      InpScoreBb         = 1;        // Pts for Bollinger band touch + reversal
input int      InpScoreMacd       = 1;        // Pts for MACD histogram momentum
input int      InpScoreStoch      = 1;        // Pts for Stochastic K>D in OS/OB zone
input int      InpScoreVolume     = 1;        // Pts for tick volume > average
input int      InpScorePriceAction = 2;       // Pts for pin/engulfing/wick price action
input int      InpScoreMeanReversion = 0;     // Bonus for BB outer + RSI extreme (disabled: counter-trend)
input int      InpScoreSwingReject = 0;       // Bonus for swing rejection (disabled: counter-trend)
input int      InpScoreMomentum   = 2;        // Pts for Momentum indicator on the side of trend
input int      InpScoreInsideBar  = 3;        // Pts for Inside-Bar continuation setup (Volman/Babypips)
input int      InpScoreNR4        = 2;        // Pts for Narrow-Range-4 squeeze (Fisher)
input int      InpScoreNR7Bonus   = 1;        // Extra pts when NR7 (smallest of 7)
input int      InpScoreBbSqueeze  = 2;        // Pts for Bollinger Squeeze breakout
input double   InpBbSqueezeRatio  = 0.7;      // Curr BB width < ratio * avg BB width for squeeze
input double   InpRsiExtremeOversold = 30.0;  // RSI level for mean-reversion BUY trigger
input double   InpRsiExtremeOverbought = 70.0;// RSI level for mean-reversion SELL trigger
input int      InpSwingLookback   = 20;       // Bars to look back for swing high/low
input bool     InpRequirePriceAction = true;  // Hard-require a reversal candle (boosts win rate)
input bool     InpRequireRegimeAlign = false; // If true, only trade matching detected regime
input bool     InpStrictTrendOnly    = true;  // Mandatory: BUY only if M5 trend BULLISH, SELL only if BEARISH
input bool     InpRequireH1Bias      = true;  // Mandatory: price must be on right side of H1 EMA200
input bool     InpRequireMomentum    = true;  // Mandatory: Momentum indicator must confirm direction
input bool     InpRequireMacdAccel   = true;  // Mandatory: MACD histogram accelerating with trend
input double   InpMomentumMinDist    = 0.10;  // Min |Momentum - 100| for confirmation

//--- Volatility (ATR on M1 vs its own baseline)
input group "=== Volatility Filter ==="
input int      InpAtrPeriod       = 14;       // ATR Period
input int      InpAtrBaselineBars = 50;       // Bars to average for ATR baseline
input double   InpAtrMinMultiple  = 0.5;      // ATR min (fraction of baseline)
input double   InpAtrMaxMultiple  = 3.0;      // ATR max (multiple of baseline)

//--- Spread Protection
input group "=== Spread Protection ==="
input int      InpMaxSpreadEURUSD = 15;       // Max spread EURUSD (points)
input int      InpMaxSpreadGBPUSD = 20;       // Max spread GBPUSD (points)
input int      InpMaxSpreadUSDJPY = 18;       // Max spread USDJPY (points)
input int      InpMaxSpreadOther  = 20;       // Max spread Other (points)
input int      InpSpikeCount      = 3;        // Spread spikes to trigger pause
input int      InpSpikeWindow     = 600;      // Spike window (seconds)
input int      InpSpikePause      = 1800;     // Pause after spike detect (seconds)

//--- Session Filter
input group "=== Session Filter ==="
input bool     InpUseSessionFilter = true;    // Restrict trading to London/NY (off = 24h)
input int      InpLondonStart     = 7;        // London start (hour UTC)
input int      InpLondonEnd       = 16;       // London end (hour UTC, extended to cover NY overlap)
input int      InpNewYorkStart    = 13;       // New York start (hour UTC)
input int      InpNewYorkEnd      = 20;       // New York end (hour UTC, extended)
input bool     InpAllowAsianSession = false;  // Also allow Asian session (00:00-06:00 UTC)
input int      InpAsianStart      = 0;        // Asian start (hour UTC)
input int      InpAsianEnd        = 6;        // Asian end (hour UTC)
input bool     InpBlockFriday     = true;     // Block Friday final 2 hours
input bool     InpBlockSunday     = true;     // Block Sunday open

//--- Risk Management
input group "=== Risk Management ==="
input double   InpRiskPercent     = 0.5;      // Risk per trade (% balance, lower = safer for small accounts)
input double   InpMinMarginLevel  = 300.0;    // Min margin level (%) to trade
input double   InpSlAtrMult       = 1.2;      // SL = ATR * multiplier (tighter SL = smaller losses)
input double   InpTpAtrMult       = 2.4;      // TP = ATR * multiplier (RR=2: big wins compensate)
input double   InpMinRR           = 2.0;      // Minimum risk:reward (asymmetric: big wins, small losses)
input double   InpMaxSpreadRatio  = 0.30;     // Skip if spread > X * SL distance
input bool     InpUseSwingSL      = true;     // Use swing high/low for SL placement

//--- Position Management
input group "=== Position Management ==="
input double   InpBePct           = 40.0;     // Move SL to BE at % of TP (40% = 0.8R)
input double   InpTrailStartPct   = 50.0;     // Trailing starts at % of TP (50% = 1R)
input double   InpTrailAtrMult    = 0.6;      // Trailing ATR multiplier (give runner room)
input bool     InpUsePartialClose = true;     // Partial close at 1R (50% of 2R TP)
input double   InpPartialPct      = 50.0;     // Partial close % (locks half profit at 1R)
input double   InpPartialTriggerPct = 50.0;   // Trigger partial at this % of TP (50% = 1R)
input int      InpTimeStopBars    = 24;       // Time-stop (exec TF bars, 0=off)

//--- Drawdown Protection
input group "=== Drawdown Protection ==="
input double   InpDailyMaxDD      = 5.0;      // Daily drawdown limit (%)
input int      InpConsecLossPause = 2;        // Consecutive losses to pause (lower = stricter)
input int      InpLossPauseMin    = 240;      // Pause after consec losses (min)
input double   InpEquityKillPct   = 92.0;     // Equity kill % (force close below)

//--- Cooldown
input group "=== Cooldown ==="
input int      InpCooldownMin     = 30;       // Cooldown between same-dir trades (min)

//--- Execution
input group "=== Execution ==="
input int      InpSlippage        = 10;       // Max slippage (points)
input int      InpMaxRetries      = 3;        // Order retry attempts
input ulong    InpMagic           = 20240101; // EA magic number

//--- Confluence indicator parameters
input group "=== Confluence Indicators ==="
input int      InpEma50Period     = 50;       // Mid-term EMA period
input int      InpBbPeriod        = 20;       // Bollinger period
input double   InpBbDeviation     = 2.0;      // Bollinger deviation
input int      InpMacdFast        = 12;       // MACD fast EMA
input int      InpMacdSlow        = 26;       // MACD slow EMA
input int      InpMacdSignal      = 9;        // MACD signal SMA
input int      InpMomentumPeriod  = 14;       // Momentum indicator period
input int      InpStochK          = 5;        // Stochastic %K period
input int      InpStochD          = 3;        // Stochastic %D period
input int      InpStochSlow       = 3;        // Stochastic slowing
input double   InpStochOversold   = 30.0;     // Stochastic oversold level
input double   InpStochOverbought = 70.0;     // Stochastic overbought level

//--- Debug
input group "=== Debug ==="
input bool     InpDebugMode       = false;    // Verbose journal logging
input bool     InpDebugSkipReasons = false;   // Log reason for each skipped entry (very verbose)
input bool     InpDebugScores     = false;    // Log confluence scores for each bar

//====================================================================
// ENUMERATIONS
//====================================================================
enum ENUM_TREND_DIR
{
   TREND_BULLISH = 1,
   TREND_BEARISH = -1,
   TREND_NONE    = 0
};

enum ENUM_SIGNAL
{
   SIGNAL_BUY  = 1,
   SIGNAL_SELL = -1,
   SIGNAL_NONE = 0
};

//====================================================================
// CLASS: CLogger - Performance & Trade Logging
//====================================================================
class CLogger
{
private:
   string m_prefix;
public:
   CLogger() : m_prefix("SCALPER") {}

   void Info(string msg)
   {
      Print("[", m_prefix, "] ", msg);
   }

   void Trade(string symbol, string direction, string reason,
              double ema9, double ema21, double rsi, double adx,
              double atr, double spread, double lots, double marginLvl,
              double pl, int durationSec)
   {
      string log = StringFormat(
         "[%s] TRADE: %s %s | Reason: %s | EMA9=%.5f EMA21=%.5f RSI=%.2f ADX=%.2f ATR=%.5f | Spread=%.1f Lots=%.2f Margin%%=%.1f | P/L=%.2f Duration=%ds",
         TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
         symbol, direction, reason,
         ema9, ema21, rsi, adx, atr,
         spread, lots, marginLvl, pl, durationSec);
      Print(log);
   }

   void Execution(string msg)
   {
      Print("[", m_prefix, "][EXEC] ", msg);
   }
};

//====================================================================
// CLASS: CSessionFilter - Trading Session Validation
//====================================================================
class CSessionFilter
{
public:
   bool IsAllowed()
   {
      MqlDateTime dt;
      TimeCurrent(dt);

      // Block Sunday
      if(InpBlockSunday && dt.day_of_week == 0)
         return false;

      // Block Saturday
      if(dt.day_of_week == 6)
         return false;

      // Block Friday final 2 hours
      if(InpBlockFriday && dt.day_of_week == 5 && dt.hour >= 22)
         return false;

      // Session filter off = 24h allowed (still respects weekend/Friday blocks)
      if(!InpUseSessionFilter)
         return true;

      int hour = dt.hour;

      if(hour >= InpLondonStart && hour < InpLondonEnd)   return true;
      if(hour >= InpNewYorkStart && hour < InpNewYorkEnd) return true;
      if(InpAllowAsianSession &&
         hour >= InpAsianStart && hour < InpAsianEnd)     return true;

      return false;
   }
};

//====================================================================
// CLASS: CSpreadGuard - Spread Protection & Spike Detection
//====================================================================
class CSpreadGuard
{
private:
   datetime m_spikeTimestamps[];
   datetime m_pauseUntil;
   int      m_maxSpread;

   void DetermineMaxSpread()
   {
      string sym = _Symbol;
      if(StringFind(sym, "EURUSD") >= 0)       m_maxSpread = InpMaxSpreadEURUSD;
      else if(StringFind(sym, "GBPUSD") >= 0)  m_maxSpread = InpMaxSpreadGBPUSD;
      else if(StringFind(sym, "USDJPY") >= 0)  m_maxSpread = InpMaxSpreadUSDJPY;
      else                                      m_maxSpread = InpMaxSpreadOther;
   }

public:
   CSpreadGuard() : m_pauseUntil(0), m_maxSpread(20)
   {
      DetermineMaxSpread();
   }

   void Init()
   {
      DetermineMaxSpread();
      m_pauseUntil = 0;
      ArrayFree(m_spikeTimestamps);
   }

   bool IsSpreadOk()
   {
      datetime now = TimeCurrent();

      // Check if in pause
      if(now < m_pauseUntil)
         return false;

      int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

      if(spread > m_maxSpread)
      {
         // Record spike
         int size = ArraySize(m_spikeTimestamps);
         ArrayResize(m_spikeTimestamps, size + 1);
         m_spikeTimestamps[size] = now;

         // Remove old spikes outside window
         int valid = 0;
         for(int i = 0; i < ArraySize(m_spikeTimestamps); i++)
         {
            if((now - m_spikeTimestamps[i]) <= InpSpikeWindow)
            {
               m_spikeTimestamps[valid] = m_spikeTimestamps[i];
               valid++;
            }
         }
         ArrayResize(m_spikeTimestamps, valid);

         // Check if too many spikes
         if(valid >= InpSpikeCount)
         {
            m_pauseUntil = now + InpSpikePause;
            ArrayFree(m_spikeTimestamps);
         }

         return false;
      }
      return true;
   }

   double GetSpread()
   {
      return (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   }
};

//====================================================================
// CLASS: CIndicators - Native MT5 Indicator Management
//====================================================================
class CIndicators
{
private:
   // M5 trend timeframe
   int m_hEmaFastM5;
   int m_hEmaSlowM5;
   int m_hEma50M5;
   int m_hAdxM5;
   int m_hAtrM5;

   // Execution timeframe (configurable, defaults M5)
   int m_hEmaFastX;
   int m_hEmaSlowX;
   int m_hRsiX;
   int m_hAtrX;
   int m_hBbX;
   int m_hMacdX;
   int m_hStochX;
   int m_hMomX;

   // H1 bias
   int m_hEmaH1;

public:
   ENUM_TIMEFRAMES m_execTF;

   double EmaFastM5[], EmaSlowM5[], Ema50M5[];
   double AdxMainM5[], AdxPlusM5[], AdxMinusM5[];
   double AtrM5[];
   double EmaFastM1[], EmaSlowM1[];   // names kept for backward-compat (now on ExecTF)
   double RsiM1[];                    // on ExecTF
   double AtrM1[];                    // on ExecTF
   double BbUpper[], BbLower[], BbMid[];
   double MacdMain[], MacdSignal[];
   double StochK[], StochD[];
   double Momentum[];
   double EmaH1[];

   CIndicators()
   {
      m_hEmaFastM5 = INVALID_HANDLE;
      m_hEmaSlowM5 = INVALID_HANDLE;
      m_hEma50M5   = INVALID_HANDLE;
      m_hAdxM5     = INVALID_HANDLE;
      m_hAtrM5     = INVALID_HANDLE;
      m_hEmaFastX  = INVALID_HANDLE;
      m_hEmaSlowX  = INVALID_HANDLE;
      m_hRsiX      = INVALID_HANDLE;
      m_hAtrX      = INVALID_HANDLE;
      m_hBbX       = INVALID_HANDLE;
      m_hMacdX     = INVALID_HANDLE;
      m_hStochX    = INVALID_HANDLE;
      m_hMomX      = INVALID_HANDLE;
      m_hEmaH1     = INVALID_HANDLE;
      m_execTF     = PERIOD_M5;
   }

   bool Init()
   {
      m_execTF = (InpExecutionTF == 0) ? PERIOD_M5 : InpExecutionTF;

      // M5 trend / structure
      m_hEmaFastM5 = iMA(_Symbol, PERIOD_M5, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEmaSlowM5 = iMA(_Symbol, PERIOD_M5, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma50M5   = iMA(_Symbol, PERIOD_M5, InpEma50Period, 0, MODE_EMA, PRICE_CLOSE);
      m_hAdxM5     = iADX(_Symbol, PERIOD_M5, InpAdxPeriod);
      m_hAtrM5     = iATR(_Symbol, PERIOD_M5, InpAtrPeriod);

      // Execution-timeframe indicators
      m_hEmaFastX  = iMA(_Symbol, m_execTF, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEmaSlowX  = iMA(_Symbol, m_execTF, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hRsiX      = iRSI(_Symbol, m_execTF, InpRsiPeriod, PRICE_CLOSE);
      m_hAtrX      = iATR(_Symbol, m_execTF, InpAtrPeriod);
      m_hBbX       = iBands(_Symbol, m_execTF, InpBbPeriod, 0, InpBbDeviation, PRICE_CLOSE);
      m_hMacdX     = iMACD(_Symbol, m_execTF, InpMacdFast, InpMacdSlow, InpMacdSignal, PRICE_CLOSE);
      m_hStochX    = iStochastic(_Symbol, m_execTF, InpStochK, InpStochD, InpStochSlow,
                                 MODE_SMA, STO_LOWHIGH);
      m_hMomX      = iMomentum(_Symbol, m_execTF, InpMomentumPeriod, PRICE_CLOSE);

      // H1 bias
      if(InpUseH1Filter)
         m_hEmaH1 = iMA(_Symbol, PERIOD_H1, InpH1EmaPeriod, 0, MODE_EMA, PRICE_CLOSE);

      // Validate
      if(m_hEmaFastM5 == INVALID_HANDLE || m_hEmaSlowM5 == INVALID_HANDLE ||
         m_hEma50M5   == INVALID_HANDLE ||
         m_hAdxM5 == INVALID_HANDLE || m_hAtrM5 == INVALID_HANDLE ||
         m_hEmaFastX == INVALID_HANDLE || m_hEmaSlowX == INVALID_HANDLE ||
         m_hRsiX == INVALID_HANDLE || m_hAtrX == INVALID_HANDLE ||
         m_hBbX == INVALID_HANDLE || m_hMacdX == INVALID_HANDLE ||
         m_hStochX == INVALID_HANDLE || m_hMomX == INVALID_HANDLE)
         return false;

      if(InpUseH1Filter && m_hEmaH1 == INVALID_HANDLE)
         return false;

      return true;
   }

   bool Update()
   {
      ArraySetAsSeries(EmaFastM5, true);
      ArraySetAsSeries(EmaSlowM5, true);
      ArraySetAsSeries(Ema50M5,   true);
      ArraySetAsSeries(AdxMainM5, true);
      ArraySetAsSeries(AdxPlusM5, true);
      ArraySetAsSeries(AdxMinusM5, true);
      ArraySetAsSeries(AtrM5, true);
      ArraySetAsSeries(EmaFastM1, true);
      ArraySetAsSeries(EmaSlowM1, true);
      ArraySetAsSeries(RsiM1, true);
      ArraySetAsSeries(AtrM1, true);
      ArraySetAsSeries(BbUpper, true);
      ArraySetAsSeries(BbLower, true);
      ArraySetAsSeries(BbMid,   true);
      ArraySetAsSeries(MacdMain,   true);
      ArraySetAsSeries(MacdSignal, true);
      ArraySetAsSeries(StochK, true);
      ArraySetAsSeries(StochD, true);
      ArraySetAsSeries(Momentum, true);
      ArraySetAsSeries(EmaH1, true);

      int need = MathMax(InpTrendBars + 5, 10);

      if(CopyBuffer(m_hEmaFastM5, 0, 0, need, EmaFastM5) < need) return false;
      if(CopyBuffer(m_hEmaSlowM5, 0, 0, need, EmaSlowM5) < need) return false;
      if(CopyBuffer(m_hEma50M5,   0, 0, need, Ema50M5)   < need) return false;
      if(CopyBuffer(m_hAdxM5, 0, 0, need, AdxMainM5)     < need) return false;
      if(CopyBuffer(m_hAdxM5, 1, 0, need, AdxPlusM5)     < need) return false;
      if(CopyBuffer(m_hAdxM5, 2, 0, need, AdxMinusM5)    < need) return false;
      if(CopyBuffer(m_hAtrM5, 0, 0, need, AtrM5)         < need) return false;

      int needX = MathMax(InpAtrBaselineBars + 5,
                          MathMax(InpRsiCrossLookback + 5, 30));
      if(CopyBuffer(m_hEmaFastX, 0, 0, needX, EmaFastM1) < needX) return false;
      if(CopyBuffer(m_hEmaSlowX, 0, 0, needX, EmaSlowM1) < needX) return false;
      if(CopyBuffer(m_hRsiX,     0, 0, needX, RsiM1)     < needX) return false;
      if(CopyBuffer(m_hAtrX,     0, 0, needX, AtrM1)     < needX) return false;

      int needConf = 10;
      if(CopyBuffer(m_hBbX,   0, 0, needConf, BbMid)       < needConf) return false;
      if(CopyBuffer(m_hBbX,   1, 0, needConf, BbUpper)     < needConf) return false;
      if(CopyBuffer(m_hBbX,   2, 0, needConf, BbLower)     < needConf) return false;
      if(CopyBuffer(m_hMacdX, 0, 0, needConf, MacdMain)    < needConf) return false;
      if(CopyBuffer(m_hMacdX, 1, 0, needConf, MacdSignal)  < needConf) return false;
      if(CopyBuffer(m_hStochX, 0, 0, needConf, StochK)     < needConf) return false;
      if(CopyBuffer(m_hStochX, 1, 0, needConf, StochD)     < needConf) return false;
      if(CopyBuffer(m_hMomX,   0, 0, needConf, Momentum)   < needConf) return false;

      if(InpUseH1Filter)
      {
         if(CopyBuffer(m_hEmaH1, 0, 0, 3, EmaH1) < 3) return false;
      }

      return true;
   }

   ENUM_TIMEFRAMES ExecTF() { return m_execTF; }

   void Deinit()
   {
      if(m_hEmaFastM5 != INVALID_HANDLE) IndicatorRelease(m_hEmaFastM5);
      if(m_hEmaSlowM5 != INVALID_HANDLE) IndicatorRelease(m_hEmaSlowM5);
      if(m_hEma50M5   != INVALID_HANDLE) IndicatorRelease(m_hEma50M5);
      if(m_hAdxM5     != INVALID_HANDLE) IndicatorRelease(m_hAdxM5);
      if(m_hAtrM5     != INVALID_HANDLE) IndicatorRelease(m_hAtrM5);
      if(m_hEmaFastX  != INVALID_HANDLE) IndicatorRelease(m_hEmaFastX);
      if(m_hEmaSlowX  != INVALID_HANDLE) IndicatorRelease(m_hEmaSlowX);
      if(m_hRsiX      != INVALID_HANDLE) IndicatorRelease(m_hRsiX);
      if(m_hAtrX      != INVALID_HANDLE) IndicatorRelease(m_hAtrX);
      if(m_hBbX       != INVALID_HANDLE) IndicatorRelease(m_hBbX);
      if(m_hMacdX     != INVALID_HANDLE) IndicatorRelease(m_hMacdX);
      if(m_hStochX    != INVALID_HANDLE) IndicatorRelease(m_hStochX);
      if(m_hMomX      != INVALID_HANDLE) IndicatorRelease(m_hMomX);
      if(m_hEmaH1     != INVALID_HANDLE) IndicatorRelease(m_hEmaH1);
   }
};

//====================================================================
// CLASS: CMarketStructure - Trend Detection (M5 + H1 bias)
//====================================================================
class CMarketStructure
{
private:
   CIndicators *m_ind;

public:
   CMarketStructure() : m_ind(NULL) {}
   void Init(CIndicators *ind) { m_ind = ind; }

   ENUM_TREND_DIR GetTrend()
   {
      if(m_ind == NULL) return TREND_NONE;

      // ADX filter
      if(m_ind.AdxMainM5[1] < InpAdxMin)
         return TREND_NONE;

      // EMA alignment
      bool emaFastAbove = (m_ind.EmaFastM5[1] > m_ind.EmaSlowM5[1]);
      bool emaFastBelow = (m_ind.EmaFastM5[1] < m_ind.EmaSlowM5[1]);

      // EMA21 slope
      double slope = m_ind.EmaSlowM5[1] - m_ind.EmaSlowM5[3]; // 2-bar delta
      double slopePerBar = slope / 2.0;
      double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      double slopePoints = slopePerBar / point;

      // Price above/below both EMAs for N bars
      MqlRates m5Rates[];
      ArraySetAsSeries(m5Rates, true);
      int copied = CopyRates(_Symbol, PERIOD_M5, 0, InpTrendBars + 2, m5Rates);
      if(copied < InpTrendBars + 1)
         return TREND_NONE;

      // Check bullish
      if(emaFastAbove && slopePoints >= InpSlopeMinPoints)
      {
         bool allAbove = true;
         for(int i = 1; i <= InpTrendBars; i++)
         {
            if(m5Rates[i].close <= m_ind.EmaFastM5[i] || m5Rates[i].close <= m_ind.EmaSlowM5[i])
            {
               allAbove = false;
               break;
            }
         }
         if(allAbove)
         {
            // H1 filter
            if(InpUseH1Filter)
            {
               double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
               if(price < m_ind.EmaH1[0])
                  return TREND_NONE;
            }
            return TREND_BULLISH;
         }
      }

      // Check bearish
      if(emaFastBelow && slopePoints <= -InpSlopeMinPoints)
      {
         bool allBelow = true;
         for(int i = 1; i <= InpTrendBars; i++)
         {
            if(m5Rates[i].close >= m_ind.EmaFastM5[i] || m5Rates[i].close >= m_ind.EmaSlowM5[i])
            {
               allBelow = false;
               break;
            }
         }
         if(allBelow)
         {
            // H1 filter
            if(InpUseH1Filter)
            {
               double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
               if(price > m_ind.EmaH1[0])
                  return TREND_NONE;
            }
            return TREND_BEARISH;
         }
      }

      return TREND_NONE;
   }
};

//====================================================================
// CLASS: CVolatilityFilter - ATR-based Volatility Gate
//====================================================================
class CVolatilityFilter
{
private:
   CIndicators *m_ind;

public:
   CVolatilityFilter() : m_ind(NULL) {}
   void Init(CIndicators *ind) { m_ind = ind; }

   bool IsVolatilityOk()
   {
      if(m_ind == NULL) return false;

      double currentAtr = m_ind.AtrM1[1];
      if(currentAtr <= 0) return false;

      // Apple-to-apple: compare M1 ATR vs its own N-bar moving average.
      int avail = ArraySize(m_ind.AtrM1);
      int count = MathMin(InpAtrBaselineBars, avail - 1);
      if(count < 5) return true;  // not enough history yet — don't block

      double sum = 0;
      for(int i = 1; i <= count; i++)
         sum += m_ind.AtrM1[i];
      double avgAtr = sum / count;
      if(avgAtr <= 0) return false;

      if(currentAtr < avgAtr * InpAtrMinMultiple)
         return false;
      if(currentAtr > avgAtr * InpAtrMaxMultiple)
         return false;

      return true;
   }

   double GetBaselineAtr()
   {
      int avail = ArraySize(m_ind.AtrM1);
      int count = MathMin(InpAtrBaselineBars, avail - 1);
      if(count < 5) return 0;
      double sum = 0;
      for(int i = 1; i <= count; i++)
         sum += m_ind.AtrM1[i];
      return sum / count;
   }

   double GetCurrentAtr()
   {
      if(ArraySize(m_ind.AtrM1) > 1)
         return m_ind.AtrM1[1];
      return 0;
   }
};

//====================================================================
// CLASS: CSignalEngine - Confluence-Scored Entry Engine
//
// Replaces the strict AND chain with a points-based system:
// each independent strategy/confirmation contributes points toward
// the same direction. Trade fires only when the total score for a
// direction reaches InpMinConfluenceScore.
//
// Components (each scored independently for BUY and SELL):
//   - M5 trend (EMA9/21 alignment + slope)        InpScoreTrendEma
//   - M5 ADX > threshold                          InpScoreAdx
//   - H1 EMA200 bias                              InpScoreH1Bias
//   - M5 EMA50 mid-term bias                      InpScoreEma50
//   - Pullback to EMA zone (exec TF)              InpScorePullback
//   - RSI on correct side of 50 (exec TF)         InpScoreRsiLevel
//   - RSI crossed 50 in last N bars (exec TF)     InpScoreRsiCross
//   - Bollinger reversal (touch + close back in)  InpScoreBb
//   - MACD histogram momentum                     InpScoreMacd
//   - Stochastic K>D in OS/OB zone                InpScoreStoch
//   - Tick volume above average                   InpScoreVolume
//   - Price action pattern                        InpScorePriceAction
//====================================================================
class CSignalEngine
{
private:
   CIndicators *m_ind;

   //--- price action helpers
   bool IsBullishPinBar(const MqlRates &rate)
   {
      double body = MathAbs(rate.close - rate.open);
      double lowerWick = MathMin(rate.open, rate.close) - rate.low;
      if(body <= 0) body = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      return (lowerWick / body >= InpPinWickRatio && rate.close >= rate.open);
   }

   bool IsBearishPinBar(const MqlRates &rate)
   {
      double body = MathAbs(rate.close - rate.open);
      double upperWick = rate.high - MathMax(rate.open, rate.close);
      if(body <= 0) body = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      return (upperWick / body >= InpPinWickRatio && rate.close <= rate.open);
   }

   bool IsBullishEngulfing(const MqlRates &prev, const MqlRates &curr)
   {
      return (prev.close < prev.open &&
              curr.close > curr.open &&
              curr.close > prev.open &&
              curr.open <= prev.close);
   }

   bool IsBearishEngulfing(const MqlRates &prev, const MqlRates &curr)
   {
      return (prev.close > prev.open &&
              curr.close < curr.open &&
              curr.close < prev.open &&
              curr.open >= prev.close);
   }

   bool RsiCrossedAbove50()
   {
      for(int i = 1; i <= InpRsiCrossLookback; i++)
      {
         if(i + 1 >= ArraySize(m_ind.RsiM1)) break;
         if(m_ind.RsiM1[i] >= 50.0 && m_ind.RsiM1[i + 1] < 50.0)
            return true;
      }
      return false;
   }

   bool RsiCrossedBelow50()
   {
      for(int i = 1; i <= InpRsiCrossLookback; i++)
      {
         if(i + 1 >= ArraySize(m_ind.RsiM1)) break;
         if(m_ind.RsiM1[i] <= 50.0 && m_ind.RsiM1[i + 1] > 50.0)
            return true;
      }
      return false;
   }

   //--- score components — return points >= 0
   // Trend score is independent of CMarketStructure: scores by raw M5 EMA
   // alignment, with partial credit for weak-trend conditions. This lets
   // confluence still fire when strict trend rules (slope, 3-bar stack, ADX)
   // are not all simultaneously satisfied — common on M5 EURUSD.
   int ScoreTrendEma(bool bullish)
   {
      if(ArraySize(m_ind.EmaFastM5) < 2 || ArraySize(m_ind.EmaSlowM5) < 2)
         return 0;
      double f = m_ind.EmaFastM5[1];
      double s = m_ind.EmaSlowM5[1];
      double fPrev = m_ind.EmaFastM5[2];
      bool aligned = bullish ? (f > s) : (f < s);
      bool slope   = bullish ? (f > fPrev) : (f < fPrev);
      if(!aligned) return 0;
      // 1 point for raw alignment, 2 if slope also confirms direction
      return slope ? InpScoreTrendEma : MathMax(1, InpScoreTrendEma - 1);
   }

   int ScoreAdx()
   {
      if(ArraySize(m_ind.AdxMainM5) < 2) return 0;
      return (m_ind.AdxMainM5[1] >= InpAdxMin) ? InpScoreAdx : 0;
   }

   int ScoreH1Bias(bool bullish)
   {
      if(!InpUseH1Filter) return 0;
      if(ArraySize(m_ind.EmaH1) < 2) return 0;
      double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bullish && price > m_ind.EmaH1[1]) return InpScoreH1Bias;
      if(!bullish && price < m_ind.EmaH1[1]) return InpScoreH1Bias;
      return 0;
   }

   int ScoreEma50(bool bullish)
   {
      if(ArraySize(m_ind.Ema50M5) < 2) return 0;
      double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bullish && price > m_ind.Ema50M5[1]) return InpScoreEma50;
      if(!bullish && price < m_ind.Ema50M5[1]) return InpScoreEma50;
      return 0;
   }

   int ScorePullback(bool bullish, double price)
   {
      if(ArraySize(m_ind.EmaFastM1) < 2 || ArraySize(m_ind.EmaSlowM1) < 2 ||
         ArraySize(m_ind.AtrM1) < 2) return 0;
      double emaFast = m_ind.EmaFastM1[1];
      double emaSlow = m_ind.EmaSlowM1[1];
      double atr     = m_ind.AtrM1[1];
      double tol     = atr * InpPullbackAtrMult;
      bool inZone    = (MathAbs(price - emaFast) <= tol) ||
                       (price >= MathMin(emaFast, emaSlow) &&
                        price <= MathMax(emaFast, emaSlow));
      if(!inZone) return 0;
      // Direction-aware: only score in the same direction as the EMA slope.
      if(bullish && emaFast > emaSlow) return InpScorePullback;
      if(!bullish && emaFast < emaSlow) return InpScorePullback;
      return 0;
   }

   int ScoreRsiLevel(bool bullish)
   {
      if(ArraySize(m_ind.RsiM1) < 2) return 0;
      double rsi = m_ind.RsiM1[1];
      if(bullish && rsi >= InpRsiBuyLevel) return InpScoreRsiLevel;
      if(!bullish && rsi <= InpRsiSellLevel) return InpScoreRsiLevel;
      return 0;
   }

   int ScoreRsiCross(bool bullish)
   {
      if(bullish && RsiCrossedAbove50()) return InpScoreRsiCross;
      if(!bullish && RsiCrossedBelow50()) return InpScoreRsiCross;
      return 0;
   }

   int ScoreBollinger(bool bullish, const MqlRates &lastRate)
   {
      if(ArraySize(m_ind.BbUpper) < 2 || ArraySize(m_ind.BbLower) < 2) return 0;
      if(bullish)
      {
         // Touched lower band and closed back above it = mean-reversion long signal
         bool touched = (lastRate.low  <= m_ind.BbLower[1]);
         bool closedIn = (lastRate.close > m_ind.BbLower[1]);
         if(touched && closedIn) return InpScoreBb;
      }
      else
      {
         bool touched = (lastRate.high >= m_ind.BbUpper[1]);
         bool closedIn = (lastRate.close < m_ind.BbUpper[1]);
         if(touched && closedIn) return InpScoreBb;
      }
      return 0;
   }

   int ScoreMacd(bool bullish)
   {
      if(ArraySize(m_ind.MacdMain) < 3 || ArraySize(m_ind.MacdSignal) < 3) return 0;
      double histNow  = m_ind.MacdMain[1] - m_ind.MacdSignal[1];
      double histPrev = m_ind.MacdMain[2] - m_ind.MacdSignal[2];
      if(bullish && histNow > 0 && histNow > histPrev) return InpScoreMacd;
      if(!bullish && histNow < 0 && histNow < histPrev) return InpScoreMacd;
      return 0;
   }

   int ScoreStoch(bool bullish)
   {
      if(ArraySize(m_ind.StochK) < 2 || ArraySize(m_ind.StochD) < 2) return 0;
      double k = m_ind.StochK[1];
      double d = m_ind.StochD[1];
      if(bullish && k > d && k <= InpStochOverbought && k >= 0)
      {
         // K crossing up from oversold = strong long signal
         if(k <= InpStochOversold + 20.0) return InpScoreStoch;
      }
      if(!bullish && k < d && k >= InpStochOversold)
      {
         if(k >= InpStochOverbought - 20.0) return InpScoreStoch;
      }
      return 0;
   }

   int ScoreVolume(const long &volumes[])
   {
      if(ArraySize(volumes) < 5) return 0;
      long avg = (volumes[1] + volumes[2] + volumes[3] + volumes[4]) / 4;
      if(volumes[1] > avg) return InpScoreVolume;
      return 0;
   }

   //--- Momentum (iMomentum oscillates around 100)
   int ScoreMomentum(bool bullish)
   {
      if(ArraySize(m_ind.Momentum) < 2) return 0;
      double mom = m_ind.Momentum[1];
      if(bullish  && mom > 100.0 + InpMomentumMinDist) return InpScoreMomentum;
      if(!bullish && mom < 100.0 - InpMomentumMinDist) return InpScoreMomentum;
      return 0;
   }

   bool HasMomentum(bool bullish)
   {
      if(ArraySize(m_ind.Momentum) < 2) return false;
      double mom = m_ind.Momentum[1];
      if(bullish  && mom > 100.0 + InpMomentumMinDist) return true;
      if(!bullish && mom < 100.0 - InpMomentumMinDist) return true;
      return false;
   }

   //--- Inside Bar continuation setup (Volman / Babypips Inside Bar Momentum)
   //   - rates[1] is the inside bar; rates[2] is the mother bar
   //   - inside if high<=mother.high AND low>=mother.low (strict containment)
   //   - bullish continuation: mother is up-bar (close>open), uptrend trend gate ensures direction
   int ScoreInsideBar(bool bullish, const MqlRates &rates[])
   {
      if(ArraySize(rates) < 3) return 0;
      double mH = rates[2].high, mL = rates[2].low;
      double iH = rates[1].high, iL = rates[1].low;
      bool inside = (iH <= mH && iL >= mL && (iH - iL) < (mH - mL));
      if(!inside) return 0;
      // For trend-continuation: mother bar must be in trade direction
      if(bullish  && rates[2].close > rates[2].open) return InpScoreInsideBar;
      if(!bullish && rates[2].close < rates[2].open) return InpScoreInsideBar;
      return 0;
   }

   //--- Narrow-Range (Mark Fisher NR4/NR7) — volatility contraction precedes expansion
   //   rates[1].range is the smallest of last 4 (NR4) or 7 (NR7) bars
   int ScoreNarrowRange(const MqlRates &rates[])
   {
      if(ArraySize(rates) < 8) return 0;
      double r1 = rates[1].high - rates[1].low;
      bool nr4 = true, nr7 = true;
      for(int i = 2; i <= 4; i++) // compare against bars 2..4
         if((rates[i].high - rates[i].low) <= r1) { nr4 = false; break; }
      if(!nr4) return 0;
      for(int i = 2; i <= 7; i++) // extend check for NR7
         if((rates[i].high - rates[i].low) <= r1) { nr7 = false; break; }
      int pts = InpScoreNR4;
      if(nr7) pts += InpScoreNR7Bonus;
      return pts;
   }

   //--- Bollinger Squeeze (volatility contraction relative to baseline)
   //   Current BB width < ratio * average BB width over last N closed bars
   int ScoreBbSqueeze(const MqlRates &rates[])
   {
      int n = ArraySize(m_ind.BbUpper);
      if(n < 6) return 0;
      double cur = m_ind.BbUpper[1] - m_ind.BbLower[1];
      double sum = 0.0; int cnt = 0;
      for(int i = 2; i < MathMin(n, 7); i++)
      {
         double w = m_ind.BbUpper[i] - m_ind.BbLower[i];
         if(w > 0) { sum += w; cnt++; }
      }
      if(cnt == 0) return 0;
      double avg = sum / cnt;
      if(cur < avg * InpBbSqueezeRatio) return InpScoreBbSqueeze;
      return 0;
   }

   //--- MACD histogram accelerating (i.e. momentum growing on trend side)
   bool HasMacdAccel(bool bullish)
   {
      if(ArraySize(m_ind.MacdMain) < 3 || ArraySize(m_ind.MacdSignal) < 3) return false;
      double histNow  = m_ind.MacdMain[1] - m_ind.MacdSignal[1];
      double histPrev = m_ind.MacdMain[2] - m_ind.MacdSignal[2];
      if(bullish  && histNow > 0 && histNow > histPrev) return true;
      if(!bullish && histNow < 0 && histNow < histPrev) return true;
      return false;
   }

   //--- Strict H1 EMA200 bias gate
   bool HasH1Bias(bool bullish)
   {
      if(!InpUseH1Filter) return true; // disabled = always pass
      if(ArraySize(m_ind.EmaH1) < 2) return false;
      double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(bullish)  return (price > m_ind.EmaH1[1]);
      else         return (price < m_ind.EmaH1[1]);
   }

   int ScorePriceAction(bool bullish, const MqlRates &rates[])
   {
      if(ArraySize(rates) < 3) return 0;
      if(bullish)
      {
         bool pa = IsBullishPinBar(rates[1]) ||
                   IsBullishEngulfing(rates[2], rates[1]) ||
                   (rates[1].close > rates[1].open &&
                    (MathMin(rates[1].open, rates[1].close) - rates[1].low) >
                    MathAbs(rates[1].close - rates[1].open));
         if(pa) return InpScorePriceAction;
      }
      else
      {
         bool pa = IsBearishPinBar(rates[1]) ||
                   IsBearishEngulfing(rates[2], rates[1]) ||
                   (rates[1].close < rates[1].open &&
                    (rates[1].high - MathMax(rates[1].open, rates[1].close)) >
                    MathAbs(rates[1].close - rates[1].open));
         if(pa) return InpScorePriceAction;
      }
      return 0;
   }

public:
   CSignalEngine() : m_ind(NULL) {}
   void Init(CIndicators *ind) { m_ind = ind; }

   //--- detect simple regime: trending vs ranging
   // Returns: 1 = trending, -1 = ranging, 0 = neutral
   int DetectRegime()
   {
      if(ArraySize(m_ind.AdxMainM5) < 2 ||
         ArraySize(m_ind.BbUpper) < 2 ||
         ArraySize(m_ind.BbLower) < 2 ||
         ArraySize(m_ind.BbMid) < 2) return 0;
      double adx = m_ind.AdxMainM5[1];
      double bbW = (m_ind.BbUpper[1] - m_ind.BbLower[1]);
      double mid = m_ind.BbMid[1];
      double bbWidthPct = (mid > 0) ? (bbW / mid * 100.0) : 0;
      if(adx >= InpAdxMin && bbWidthPct >= 0.10) return 1;   // trending
      if(adx < InpAdxMin && bbWidthPct >= 0.05)  return -1;  // ranging (BB still has room)
      return 0;
   }

   //--- swing high/low rejection: did price wick into the swing zone and close back?
   int ScoreSwingRejection(bool bullish, const MqlRates &rates[])
   {
      int n = MathMin(InpSwingLookback, ArraySize(rates) - 2);
      if(n < 5) return 0;
      double swingHigh = rates[2].high;
      double swingLow  = rates[2].low;
      for(int i = 2; i <= n + 1; i++)
      {
         if(i >= ArraySize(rates)) break;
         if(rates[i].high > swingHigh) swingHigh = rates[i].high;
         if(rates[i].low  < swingLow)  swingLow  = rates[i].low;
      }
      double atr = (ArraySize(m_ind.AtrM1) > 1) ? m_ind.AtrM1[1] : 0;
      if(atr <= 0) return 0;
      double tol = atr * 0.3;
      if(bullish)
      {
         bool wickedBelow = (rates[1].low <= swingLow + tol);
         bool closedAbove = (rates[1].close > swingLow + tol);
         if(wickedBelow && closedAbove) return InpScoreSwingReject;
      }
      else
      {
         bool wickedAbove = (rates[1].high >= swingHigh - tol);
         bool closedBelow = (rates[1].close < swingHigh - tol);
         if(wickedAbove && closedBelow) return InpScoreSwingReject;
      }
      return 0;
   }

   //--- mean-reversion bonus: BB outer touch + RSI extreme + reversal candle
   int ScoreMeanReversion(bool bullish, const MqlRates &rates[])
   {
      if(ArraySize(m_ind.BbUpper) < 2 ||
         ArraySize(m_ind.BbLower) < 2 ||
         ArraySize(m_ind.RsiM1)   < 2) return 0;
      double rsi = m_ind.RsiM1[1];
      if(bullish)
      {
         bool bbTouch  = (rates[1].low <= m_ind.BbLower[1]);
         bool rsiExt   = (rsi <= InpRsiExtremeOversold);
         bool reversal = (rates[1].close > rates[1].open) ||
                         (IsBullishPinBar(rates[1])) ||
                         (ArraySize(rates) > 2 && IsBullishEngulfing(rates[2], rates[1]));
         if(bbTouch && rsiExt && reversal) return InpScoreMeanReversion;
      }
      else
      {
         bool bbTouch  = (rates[1].high >= m_ind.BbUpper[1]);
         bool rsiExt   = (rsi >= InpRsiExtremeOverbought);
         bool reversal = (rates[1].close < rates[1].open) ||
                         (IsBearishPinBar(rates[1])) ||
                         (ArraySize(rates) > 2 && IsBearishEngulfing(rates[2], rates[1]));
         if(bbTouch && rsiExt && reversal) return InpScoreMeanReversion;
      }
      return 0;
   }

   //--- hard price-action gate (returns true if any bullish/bearish reversal)
   bool HasPriceAction(bool bullish, const MqlRates &rates[])
   {
      if(ArraySize(rates) < 3) return false;
      if(bullish)
      {
         if(IsBullishPinBar(rates[1]))                       return true;
         if(IsBullishEngulfing(rates[2], rates[1]))          return true;
         // Strong bullish close with lower wick rejection
         double body = MathAbs(rates[1].close - rates[1].open);
         double lower = MathMin(rates[1].open, rates[1].close) - rates[1].low;
         if(rates[1].close > rates[1].open && lower > body * 0.5) return true;
         return false;
      }
      else
      {
         if(IsBearishPinBar(rates[1]))                       return true;
         if(IsBearishEngulfing(rates[2], rates[1]))          return true;
         double body = MathAbs(rates[1].close - rates[1].open);
         double upper = rates[1].high - MathMax(rates[1].open, rates[1].close);
         if(rates[1].close < rates[1].open && upper > body * 0.5) return true;
         return false;
      }
   }

   ENUM_SIGNAL GetSignal(ENUM_TREND_DIR trend)
   {
      if(m_ind == NULL) return SIGNAL_NONE;

      ENUM_TIMEFRAMES tf = m_ind.ExecTF();

      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      if(CopyRates(_Symbol, tf, 0, MathMax(InpSwingLookback + 5, 10), rates) < 5)
         return SIGNAL_NONE;

      long volumes[];
      ArraySetAsSeries(volumes, true);
      if(CopyTickVolume(_Symbol, tf, 0, 6, volumes) < 5) return SIGNAL_NONE;

      double price = rates[1].close;

      // Regime detection
      int regime = DetectRegime();  // 1=trend, -1=range, 0=neutral

      // Compute scores for both directions independently
      int buyScore  = 0;
      int sellScore = 0;

      buyScore  += ScoreTrendEma(true);
      sellScore += ScoreTrendEma(false);

      int adxPts = ScoreAdx();
      // ADX only adds to whichever side already has trend points
      if(buyScore > 0)  buyScore  += adxPts;
      if(sellScore > 0) sellScore += adxPts;

      buyScore  += ScoreH1Bias(true);
      sellScore += ScoreH1Bias(false);

      buyScore  += ScoreEma50(true);
      sellScore += ScoreEma50(false);

      buyScore  += ScorePullback(true, price);
      sellScore += ScorePullback(false, price);

      buyScore  += ScoreRsiLevel(true);
      sellScore += ScoreRsiLevel(false);

      buyScore  += ScoreRsiCross(true);
      sellScore += ScoreRsiCross(false);

      buyScore  += ScoreBollinger(true, rates[1]);
      sellScore += ScoreBollinger(false, rates[1]);

      buyScore  += ScoreMacd(true);
      sellScore += ScoreMacd(false);

      buyScore  += ScoreStoch(true);
      sellScore += ScoreStoch(false);

      int volPts = ScoreVolume(volumes);
      buyScore  += volPts;
      sellScore += volPts;

      buyScore  += ScorePriceAction(true,  rates);
      sellScore += ScorePriceAction(false, rates);

      // Momentum points (always on trend side)
      buyScore  += ScoreMomentum(true);
      sellScore += ScoreMomentum(false);

      // Inside-Bar continuation (Volman / Babypips) — high-probability trend continuation
      buyScore  += ScoreInsideBar(true,  rates);
      sellScore += ScoreInsideBar(false, rates);

      // Narrow-Range squeeze (Mark Fisher NR4/NR7) — direction-agnostic squeeze, both sides
      int nrPts = ScoreNarrowRange(rates);
      buyScore  += nrPts;
      sellScore += nrPts;

      // Bollinger Squeeze breakout — direction-agnostic volatility contraction
      int bbsqPts = ScoreBbSqueeze(rates);
      buyScore  += bbsqPts;
      sellScore += bbsqPts;

      // Mean-reversion bonus (BB outer + RSI extreme + reversal candle)
      // Default weight 0 (counter-trend) — only active if user enables InpScoreMeanReversion>0
      buyScore  += ScoreMeanReversion(true,  rates);
      sellScore += ScoreMeanReversion(false, rates);

      // Swing rejection bonus (price wicked into swing extreme and closed back)
      // Default weight 0 (counter-trend) — only active if user enables InpScoreSwingReject>0
      buyScore  += ScoreSwingRejection(true,  rates);
      sellScore += ScoreSwingRejection(false, rates);

      // Hard price-action gate: require ANY high-probability setup
      //   - reversal candle (pin/engulfing/wick), OR
      //   - Inside-Bar continuation, OR
      //   - Narrow-Range squeeze (NR4+), OR
      //   - Bollinger Squeeze
      // Any one of these provides an entry "trigger".
      if(InpRequirePriceAction)
      {
         bool buyIB   = (ScoreInsideBar(true,  rates) > 0);
         bool sellIB  = (ScoreInsideBar(false, rates) > 0);
         bool nrAny   = (ScoreNarrowRange(rates) > 0);
         bool sqAny   = (ScoreBbSqueeze(rates)   > 0);
         bool buyPA   = HasPriceAction(true,  rates) || buyIB  || nrAny || sqAny;
         bool sellPA  = HasPriceAction(false, rates) || sellIB || nrAny || sqAny;
         if(!buyPA)  buyScore  = 0;
         if(!sellPA) sellScore = 0;
      }

      // STRICT TREND GATE: BUY only if M5 trend is BULLISH, SELL only if BEARISH
      if(InpStrictTrendOnly)
      {
         if(trend != TREND_BULLISH) buyScore  = 0;
         if(trend != TREND_BEARISH) sellScore = 0;
      }

      // STRICT H1 BIAS GATE: price must be on right side of H1 EMA200
      if(InpRequireH1Bias)
      {
         if(!HasH1Bias(true))  buyScore  = 0;
         if(!HasH1Bias(false)) sellScore = 0;
      }

      // STRICT MOMENTUM GATE: Momentum oscillator must be on the trade side
      if(InpRequireMomentum)
      {
         if(!HasMomentum(true))  buyScore  = 0;
         if(!HasMomentum(false)) sellScore = 0;
      }

      // STRICT MACD ACCEL GATE: MACD histogram accelerating in trade direction
      if(InpRequireMacdAccel)
      {
         if(!HasMacdAccel(true))  buyScore  = 0;
         if(!HasMacdAccel(false)) sellScore = 0;
      }

      // Regime alignment (optional): block range-mode trades in strong trend & vice versa
      if(InpRequireRegimeAlign && regime != 0)
      {
         // If trending, prefer trend-following side only — i.e. require trend points
         if(regime == 1)
         {
            // require some trend points on the signaling side
            // (we just check that trend score isn't zero)
            if(ScoreTrendEma(true) == 0)  buyScore  = 0;
            if(ScoreTrendEma(false) == 0) sellScore = 0;
         }
         // If ranging, prefer mean-reversion setups (require BB or mean-rev points)
         if(regime == -1)
         {
            if(ScoreBollinger(true,  rates[1]) == 0 &&
               ScoreMeanReversion(true, rates) == 0)  buyScore  = 0;
            if(ScoreBollinger(false, rates[1]) == 0 &&
               ScoreMeanReversion(false, rates) == 0) sellScore = 0;
         }
      }

      if(InpDebugScores)
         PrintFormat("[SCALPER][SCORE] trend=%d regime=%d buy=%d sell=%d min=%d",
                     (int)trend, regime, buyScore, sellScore, InpMinConfluenceScore);

      // Final fire condition (strict gates above already enforced)
      // When InpStrictTrendOnly=true: only one side can have score > 0 by construction.
      if(buyScore >= InpMinConfluenceScore && buyScore > sellScore)
         return SIGNAL_BUY;
      if(sellScore >= InpMinConfluenceScore && sellScore > buyScore)
         return SIGNAL_SELL;

      if(InpDebugSkipReasons)
      {
         if(buyScore < InpMinConfluenceScore && sellScore < InpMinConfluenceScore)
            Print("[SCALPER][SKIP][SIGNAL] below min confluence (buy=",
                  buyScore, " sell=", sellScore, " min=",
                  InpMinConfluenceScore, ")");
      }
      return SIGNAL_NONE;
   }
};

//====================================================================
// CLASS: CRiskManager - Lot Sizing & Position Limits
//====================================================================
class CRiskManager
{
private:
   CLogger *m_log;

public:
   CRiskManager() : m_log(NULL) {}
   void Init(CLogger *log) { m_log = log; }

   int GetMaxPositions()
   {
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      if(balance < 20)  return 1;
      if(balance < 50)  return 2;
      return 3;
   }

   bool IsMarginSafe()
   {
      double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      if(marginLevel == 0) return true; // No positions
      return (marginLevel >= InpMinMarginLevel);
   }

   double CalcLotSize(double slPoints)
   {
      if(slPoints <= 0) return 0;

      double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = balance * InpRiskPercent / 100.0;
      double tickValue  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSize   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double point      = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

      if(tickValue <= 0 || tickSize <= 0 || point <= 0) return 0;

      double slMoney = slPoints * point * tickValue / tickSize;
      if(slMoney <= 0) return 0;

      double lots = riskAmount / slMoney;

      // Broker constraints
      double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
      double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
      double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

      if(lotStep <= 0) lotStep = 0.01;
      lots = MathFloor(lots / lotStep) * lotStep;
      lots = MathMax(lots, minLot);
      lots = MathMin(lots, maxLot);

      // Verify free margin
      double marginReq = 0;
      if(!OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, lots, SymbolInfoDouble(_Symbol, SYMBOL_ASK), marginReq))
         return minLot;
      if(marginReq > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.8)
         lots = minLot;

      return lots;
   }

   int CountPositions()
   {
      int count = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(PositionGetTicket(i) > 0)
         {
            if(PositionGetInteger(POSITION_MAGIC) == (long)InpMagic &&
               PositionGetString(POSITION_SYMBOL) == _Symbol)
               count++;
         }
      }
      return count;
   }

   bool HasDirectionPosition(ENUM_SIGNAL sig)
   {
      ENUM_POSITION_TYPE checkType = (sig == SIGNAL_BUY) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if(PositionGetTicket(i) > 0)
         {
            if(PositionGetInteger(POSITION_MAGIC) == (long)InpMagic &&
               PositionGetString(POSITION_SYMBOL) == _Symbol &&
               (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == checkType)
               return true;
         }
      }
      return false;
   }
};

//====================================================================
// CLASS: CDrawdownGuard - Loss & Drawdown Protection
//====================================================================
class CDrawdownGuard
{
private:
   double   m_dayStartBalance;
   int      m_dayOfYear;
   int      m_consecLosses;
   datetime m_pauseUntil;
   CLogger  *m_log;

public:
   CDrawdownGuard() : m_dayStartBalance(0), m_dayOfYear(-1),
                      m_consecLosses(0), m_pauseUntil(0), m_log(NULL) {}

   void Init(CLogger *log)
   {
      m_log = log;
      m_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      MqlDateTime dt;
      TimeCurrent(dt);
      m_dayOfYear = dt.day_of_year;
      m_consecLosses = 0;
      m_pauseUntil = 0;
   }

   void OnNewDay()
   {
      MqlDateTime dt;
      TimeCurrent(dt);
      if(dt.day_of_year != m_dayOfYear)
      {
         m_dayOfYear = dt.day_of_year;
         m_dayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
         m_consecLosses = 0;
      }
   }

   void OnTradeClosed(double profit)
   {
      if(profit < 0)
         m_consecLosses++;
      else
         m_consecLosses = 0;

      if(m_consecLosses >= InpConsecLossPause)
      {
         m_pauseUntil = TimeCurrent() + InpLossPauseMin * 60;
         if(m_log != NULL)
            m_log.Info(StringFormat("Pausing %d min after %d consecutive losses",
                       InpLossPauseMin, m_consecLosses));
         m_consecLosses = 0;
      }
   }

   bool IsAllowed()
   {
      // Pause check
      if(TimeCurrent() < m_pauseUntil)
         return false;

      // Daily drawdown check
      OnNewDay();
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      if(m_dayStartBalance > 0)
      {
         double ddPct = (m_dayStartBalance - balance) / m_dayStartBalance * 100.0;
         if(ddPct >= InpDailyMaxDD)
            return false;
      }

      return true;
   }

   bool IsEquityKill()
   {
      double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
      double balance = AccountInfoDouble(ACCOUNT_BALANCE);
      if(balance <= 0) return false;
      double pct = equity / balance * 100.0;
      return (pct < InpEquityKillPct);
   }
};

//====================================================================
// CLASS: CExecutionEngine - Order Execution with Retries
// Implemented directly on OrderSend() with no external library.
//====================================================================
class CExecutionEngine
{
private:
   CLogger *m_log;

   ENUM_ORDER_TYPE_FILLING DetectFillingMode()
   {
      long flags = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
      if((flags & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
      if((flags & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
      return ORDER_FILLING_RETURN;
   }

   double NormalizePrice(double price)
   {
      int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
      return NormalizeDouble(price, digits);
   }

   bool SendMarketOrder(ENUM_ORDER_TYPE type, double lots, double sl, double tp,
                        string comment, ulong &ticketOut)
   {
      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);

      double price = (type == ORDER_TYPE_BUY) ?
                     SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
                     SymbolInfoDouble(_Symbol, SYMBOL_BID);

      req.action       = TRADE_ACTION_DEAL;
      req.symbol       = _Symbol;
      req.volume       = lots;
      req.type         = type;
      req.price        = NormalizePrice(price);
      req.sl           = NormalizePrice(sl);
      req.tp           = NormalizePrice(tp);
      req.deviation    = InpSlippage;
      req.magic        = InpMagic;
      req.comment      = comment;
      req.type_filling = DetectFillingMode();
      req.type_time    = ORDER_TIME_GTC;

      for(int attempt = 0; attempt < InpMaxRetries; attempt++)
      {
         if(OrderSend(req, res))
         {
            if(res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED)
            {
               ticketOut = res.order;
               if(m_log != NULL)
                  m_log.Execution(StringFormat("%s filled: ticket=%I64u lots=%.2f price=%.5f sl=%.5f tp=%.5f",
                                  (type == ORDER_TYPE_BUY) ? "BUY" : "SELL",
                                  res.order, lots, req.price, req.sl, req.tp));
               return true;
            }
         }
         if(m_log != NULL)
            m_log.Execution(StringFormat("%s attempt %d failed: retcode=%d",
                            (type == ORDER_TYPE_BUY) ? "BUY" : "SELL",
                            attempt + 1, res.retcode));

         // Refresh price for next attempt
         req.price = NormalizePrice((type == ORDER_TYPE_BUY) ?
                     SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
                     SymbolInfoDouble(_Symbol, SYMBOL_BID));
         Sleep(200);
      }
      return false;
   }

public:
   CExecutionEngine() : m_log(NULL) {}

   void Init(CLogger *log)
   {
      m_log = log;
   }

   bool ExecuteBuy(double lots, double sl, double tp, string comment)
   {
      ulong ticket = 0;
      return SendMarketOrder(ORDER_TYPE_BUY, lots, sl, tp, comment, ticket);
   }

   bool ExecuteSell(double lots, double sl, double tp, string comment)
   {
      ulong ticket = 0;
      return SendMarketOrder(ORDER_TYPE_SELL, lots, sl, tp, comment, ticket);
   }

   bool ModifyPosition(ulong ticket, double sl, double tp)
   {
      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);

      req.action   = TRADE_ACTION_SLTP;
      req.symbol   = _Symbol;
      req.position = ticket;
      req.sl       = NormalizePrice(sl);
      req.tp       = NormalizePrice(tp);
      req.magic    = InpMagic;

      if(!OrderSend(req, res)) return false;
      return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
   }

   bool ClosePosition(ulong ticket)
   {
      if(!PositionSelectByTicket(ticket)) return false;

      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);

      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      double volume = PositionGetDouble(POSITION_VOLUME);

      req.action       = TRADE_ACTION_DEAL;
      req.symbol       = _Symbol;
      req.position     = ticket;
      req.volume       = volume;
      req.type         = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      req.price        = NormalizePrice((type == POSITION_TYPE_BUY) ?
                          SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK));
      req.deviation    = InpSlippage;
      req.magic        = InpMagic;
      req.type_filling = DetectFillingMode();
      req.type_time    = ORDER_TIME_GTC;

      if(!OrderSend(req, res)) return false;
      return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
   }

   bool PartialClose(ulong ticket, double lots)
   {
      if(!PositionSelectByTicket(ticket)) return false;

      MqlTradeRequest req;
      MqlTradeResult  res;
      ZeroMemory(req);
      ZeroMemory(res);

      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      req.action       = TRADE_ACTION_DEAL;
      req.symbol       = _Symbol;
      req.position     = ticket;
      req.volume       = lots;
      req.type         = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      req.price        = NormalizePrice((type == POSITION_TYPE_BUY) ?
                          SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK));
      req.deviation    = InpSlippage;
      req.magic        = InpMagic;
      req.type_filling = DetectFillingMode();
      req.type_time    = ORDER_TIME_GTC;

      if(!OrderSend(req, res)) return false;
      return (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_PLACED);
   }
};

//====================================================================
// CLASS: CPositionManager - BE, Trailing, Partial Close, Time-Stop
//====================================================================
class CPositionManager
{
private:
   CExecutionEngine *m_exec;
   CIndicators      *m_ind;
   CDrawdownGuard   *m_dd;
   CLogger          *m_log;

   struct PositionState
   {
      ulong    ticket;
      bool     beApplied;
      bool     partialDone;
      datetime openTime;
   };

   PositionState m_states[];

   int FindState(ulong ticket)
   {
      for(int i = 0; i < ArraySize(m_states); i++)
         if(m_states[i].ticket == ticket) return i;
      return -1;
   }

   void AddState(ulong ticket, datetime openTime)
   {
      int idx = ArraySize(m_states);
      ArrayResize(m_states, idx + 1);
      m_states[idx].ticket      = ticket;
      m_states[idx].beApplied   = false;
      m_states[idx].partialDone = false;
      m_states[idx].openTime    = openTime;
   }

public:
   CPositionManager() : m_exec(NULL), m_ind(NULL), m_dd(NULL), m_log(NULL) {}

   void Init(CExecutionEngine *exec, CIndicators *ind, CDrawdownGuard *dd, CLogger *log)
   {
      m_exec = exec;
      m_ind  = ind;
      m_dd   = dd;
      m_log  = log;
   }

   void Manage()
   {
      if(m_exec == NULL || m_ind == NULL) return;

      // Equity kill check
      if(m_dd != NULL && m_dd.IsEquityKill())
      {
         CloseAll("EQUITY_KILL");
         return;
      }

      double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      double atr = (ArraySize(m_ind.AtrM1) > 1) ? m_ind.AtrM1[1] : 0;

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

         int idx = FindState(ticket);
         if(idx < 0)
         {
            AddState(ticket, (datetime)PositionGetInteger(POSITION_TIME));
            idx = FindState(ticket);
         }

         double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         double sl        = PositionGetDouble(POSITION_SL);
         double tp        = PositionGetDouble(POSITION_TP);
         double volume    = PositionGetDouble(POSITION_VOLUME);
         ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

         double currentPrice = (type == POSITION_TYPE_BUY) ?
                               SymbolInfoDouble(_Symbol, SYMBOL_BID) :
                               SymbolInfoDouble(_Symbol, SYMBOL_ASK);

         double tpDist = MathAbs(tp - openPrice);
         double profit = (type == POSITION_TYPE_BUY) ?
                         (currentPrice - openPrice) : (openPrice - currentPrice);

         // Time-stop
         if(InpTimeStopBars > 0 && m_states[idx].openTime > 0)
         {
            int elapsed = (int)((TimeCurrent() - m_states[idx].openTime) / 60);
            if(elapsed >= InpTimeStopBars && profit <= point * 5)
            {
               m_exec.ClosePosition(ticket);
               if(m_log != NULL) m_log.Info("Time-stop triggered");
               continue;
            }
         }

         if(tpDist <= 0) continue;
         double pctOfTp = profit / tpDist * 100.0;

         // Partial close at 1R (when pctOfTp >= 66.7% means 1R with 1.5R TP)
         double partialTrigger = (1.0 / InpTpAtrMult) * 100.0; // at 1R
         if(InpUsePartialClose && !m_states[idx].partialDone && pctOfTp >= partialTrigger)
         {
            double closeLots = NormalizeDouble(volume * InpPartialPct / 100.0,
                               (int)MathLog10(1.0 / SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP)));
            double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
            if(closeLots >= minLot && (volume - closeLots) >= minLot)
            {
               m_exec.PartialClose(ticket, closeLots);
               m_states[idx].partialDone = true;
               if(m_log != NULL) m_log.Info(StringFormat("Partial close %.2f lots at 1R", closeLots));
            }
            else
            {
               m_states[idx].partialDone = true; // Skip if lots too small
            }
         }

         // Break-even
         if(!m_states[idx].beApplied && pctOfTp >= InpBePct)
         {
            double spreadBuffer = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * point;
            double newSl = (type == POSITION_TYPE_BUY) ?
                           openPrice + spreadBuffer :
                           openPrice - spreadBuffer;

            bool better = (type == POSITION_TYPE_BUY) ? (newSl > sl) : (newSl < sl);
            if(better)
            {
               m_exec.ModifyPosition(ticket, newSl, tp);
               m_states[idx].beApplied = true;
               if(m_log != NULL) m_log.Info("Break-even applied");
            }
         }

         // Trailing stop
         if(pctOfTp >= InpTrailStartPct && atr > 0)
         {
            double trailDist = atr * InpTrailAtrMult;
            double newSl = (type == POSITION_TYPE_BUY) ?
                           currentPrice - trailDist :
                           currentPrice + trailDist;

            bool better = (type == POSITION_TYPE_BUY) ? (newSl > sl) : (newSl < sl);
            if(better)
            {
               m_exec.ModifyPosition(ticket, newSl, tp);
            }
         }
      }

      // Clean up states for closed positions
      CleanStates();
   }

   void CloseAll(string reason)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0) continue;
         if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         m_exec.ClosePosition(ticket);
      }
      if(m_log != NULL)
         m_log.Info("All positions closed: " + reason);
   }

private:
   void CleanStates()
   {
      PositionState temp[];
      int count = 0;
      for(int i = 0; i < ArraySize(m_states); i++)
      {
         if(PositionSelectByTicket(m_states[i].ticket))
         {
            ArrayResize(temp, count + 1);
            temp[count] = m_states[i];
            count++;
         }
      }
      ArrayFree(m_states);
      ArrayResize(m_states, count);
      for(int i = 0; i < count; i++)
         m_states[i] = temp[i];
   }
};

//====================================================================
// CLASS: CStopLossEngine - Dynamic SL Calculation
//====================================================================
class CStopLossEngine
{
private:
   CIndicators *m_ind;

   double FindSwingLow(int lookback)
   {
      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      int copied = CopyRates(_Symbol, PERIOD_M5, 0, lookback, rates);
      if(copied < 3) return 0;
      double low = rates[1].low;
      for(int i = 2; i < copied; i++)
         if(rates[i].low < low) low = rates[i].low;
      return low;
   }

   double FindSwingHigh(int lookback)
   {
      MqlRates rates[];
      ArraySetAsSeries(rates, true);
      int copied = CopyRates(_Symbol, PERIOD_M5, 0, lookback, rates);
      if(copied < 3) return 0;
      double high = rates[1].high;
      for(int i = 2; i < copied; i++)
         if(rates[i].high > high) high = rates[i].high;
      return high;
   }

public:
   CStopLossEngine() : m_ind(NULL) {}
   void Init(CIndicators *ind) { m_ind = ind; }

   double CalcBuySL(double entryPrice)
   {
      if(m_ind == NULL || ArraySize(m_ind.AtrM1) < 2) return 0;

      double atr = m_ind.AtrM1[1];
      double atrSl = entryPrice - atr * InpSlAtrMult;

      // Swing low comparison
      double swingLow = FindSwingLow(10);
      double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

      double swingSl = 0;
      if(swingLow > 0)
         swingSl = swingLow - 2 * point; // buffer below swing

      // Use the safer (further from price) stop
      double sl = 0;
      if(swingSl > 0 && swingSl < atrSl)
         sl = swingSl;
      else
         sl = atrSl;

      return sl;
   }

   double CalcSellSL(double entryPrice)
   {
      if(m_ind == NULL || ArraySize(m_ind.AtrM1) < 2) return 0;

      double atr = m_ind.AtrM1[1];
      double atrSl = entryPrice + atr * InpSlAtrMult;

      // Swing high comparison
      double swingHigh = FindSwingHigh(10);
      double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

      double swingSl = 0;
      if(swingHigh > 0)
         swingSl = swingHigh + 2 * point;

      // Use the safer stop
      double sl = 0;
      if(swingSl > 0 && swingSl > atrSl)
         sl = swingSl;
      else
         sl = atrSl;

      return sl;
   }

   double CalcTP(double entryPrice, double sl, bool isBuy)
   {
      double slDist = MathAbs(entryPrice - sl);
      double tpDist = slDist * InpTpAtrMult; // RR = 1:TpAtrMult

      // Ensure min RR
      if(tpDist / slDist < InpMinRR)
         tpDist = slDist * InpMinRR;

      if(isBuy)
         return entryPrice + tpDist;
      else
         return entryPrice - tpDist;
   }
};

//====================================================================
// CLASS: CCooldown - Trade Cooldown Management
//====================================================================
class CCooldown
{
private:
   datetime m_lastBuyTime;
   datetime m_lastSellTime;

public:
   CCooldown() : m_lastBuyTime(0), m_lastSellTime(0) {}

   void OnBuyExecuted()  { m_lastBuyTime  = TimeCurrent(); }
   void OnSellExecuted() { m_lastSellTime = TimeCurrent(); }

   bool IsBuyCooldown()
   {
      if(InpCooldownMin <= 0) return false;
      return ((TimeCurrent() - m_lastBuyTime) < InpCooldownMin * 60);
   }

   bool IsSellCooldown()
   {
      if(InpCooldownMin <= 0) return false;
      return ((TimeCurrent() - m_lastSellTime) < InpCooldownMin * 60);
   }
};

//====================================================================
// MAIN EA CLASS - Orchestrator
//====================================================================
class CExpertAdvisor
{
private:
   CLogger           m_logger;
   CSessionFilter    m_session;
   CSpreadGuard      m_spread;
   CIndicators       m_indicators;
   CMarketStructure  m_structure;
   CVolatilityFilter m_volatility;
   CSignalEngine     m_signal;
   CRiskManager      m_risk;
   CDrawdownGuard    m_drawdown;
   CExecutionEngine  m_execution;
   CPositionManager  m_posManager;
   CStopLossEngine   m_slEngine;
   CCooldown         m_cooldown;

   datetime m_lastBarTime;

   void LogSkip(string reason)
   {
      if(InpDebugSkipReasons)
         Print("[SCALPER][SKIP] ", reason);
   }

   bool IsNewBar()
   {
      ENUM_TIMEFRAMES tf = (InpExecutionTF == 0) ? PERIOD_M5 : InpExecutionTF;
      datetime barTime = iTime(_Symbol, tf, 0);
      if(barTime != m_lastBarTime)
      {
         m_lastBarTime = barTime;
         return true;
      }
      return false;
   }

public:
   CExpertAdvisor() : m_lastBarTime(0) {}

   bool OnInitialize()
   {
      if(!m_indicators.Init())
      {
         m_logger.Info("ERROR: Failed to initialize indicators");
         return false;
      }

      m_spread.Init();
      m_structure.Init(&m_indicators);
      m_volatility.Init(&m_indicators);
      m_signal.Init(&m_indicators);
      m_risk.Init(&m_logger);
      m_drawdown.Init(&m_logger);
      m_execution.Init(&m_logger);
      m_posManager.Init(&m_execution, &m_indicators, &m_drawdown, &m_logger);
      m_slEngine.Init(&m_indicators);

      m_logger.Info("InstitutionalScalper initialized on " + _Symbol);
      return true;
   }

   void OnDeinitialize()
   {
      m_indicators.Deinit();
      m_logger.Info("InstitutionalScalper deinitialized");
   }

   void OnTickProcess()
   {
      // Always manage positions (every tick for trailing)
      m_posManager.Manage();

      // Entry logic only on new M1 bar
      if(!IsNewBar()) return;

      // Update indicators
      if(!m_indicators.Update()) { LogSkip("indicators not ready"); return; }

      // Pre-entry filters
      if(!m_session.IsAllowed())    { LogSkip("session blocked"); return; }
      if(!m_spread.IsSpreadOk())    { LogSkip("spread fail"); return; }
      if(!m_drawdown.IsAllowed())   { LogSkip("drawdown lock"); return; }
      if(!m_volatility.IsVolatilityOk()) { LogSkip("volatility fail"); return; }
      if(!m_risk.IsMarginSafe())    { LogSkip("margin unsafe"); return; }

      // Check position limits
      if(m_risk.CountPositions() >= m_risk.GetMaxPositions())
      { LogSkip("max positions"); return; }

      // M5 trend (TREND_NONE is OK — confluence scoring can still fire on other
      // indicators, e.g. BB+MACD+Stoch mean-reversion, without a strong trend)
      ENUM_TREND_DIR trend = m_structure.GetTrend();

      // Get M1 signal
      ENUM_SIGNAL signal = m_signal.GetSignal(trend);
      if(signal == SIGNAL_NONE) return;  // signal engine logs its own skip reasons

      // Cooldown check
      if(signal == SIGNAL_BUY && m_cooldown.IsBuyCooldown())
      { LogSkip("buy cooldown"); return; }
      if(signal == SIGNAL_SELL && m_cooldown.IsSellCooldown())
      { LogSkip("sell cooldown"); return; }

      // No duplicate direction
      if(m_risk.HasDirectionPosition(signal))
      { LogSkip("duplicate direction"); return; }

      // Calculate SL/TP
      double entryPrice, sl, tp;
      double lots;

      if(signal == SIGNAL_BUY)
      {
         entryPrice = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         sl = m_slEngine.CalcBuySL(entryPrice);
         if(sl <= 0 || sl >= entryPrice) return;
         tp = m_slEngine.CalcTP(entryPrice, sl, true);

         // Spread-adaptive guard: refuse if spread eats > InpMaxSpreadRatio of SL distance
         double slDist  = entryPrice - sl;
         double spread  = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                           SymbolInfoDouble(_Symbol, SYMBOL_BID));
         if(slDist > 0 && spread / slDist > InpMaxSpreadRatio)
         { LogSkip("buy: spread too large vs SL"); return; }

         double slPoints = slDist / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
         lots = m_risk.CalcLotSize(slPoints);
         if(lots <= 0) return;

         if(m_execution.ExecuteBuy(lots, sl, tp, "SCALP_BUY"))
         {
            m_cooldown.OnBuyExecuted();
            m_logger.Trade(_Symbol, "BUY", "EMA_PULLBACK",
                          m_indicators.EmaFastM5[1], m_indicators.EmaSlowM5[1],
                          m_indicators.RsiM1[1], m_indicators.AdxMainM5[1],
                          m_indicators.AtrM1[1], m_spread.GetSpread(),
                          lots, AccountInfoDouble(ACCOUNT_MARGIN_LEVEL), 0, 0);
         }
      }
      else if(signal == SIGNAL_SELL)
      {
         entryPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         sl = m_slEngine.CalcSellSL(entryPrice);
         if(sl <= 0 || sl <= entryPrice) return;
         tp = m_slEngine.CalcTP(entryPrice, sl, false);

         double slDist  = sl - entryPrice;
         double spread  = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                           SymbolInfoDouble(_Symbol, SYMBOL_BID));
         if(slDist > 0 && spread / slDist > InpMaxSpreadRatio)
         { LogSkip("sell: spread too large vs SL"); return; }

         double slPoints = slDist / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
         lots = m_risk.CalcLotSize(slPoints);
         if(lots <= 0) return;

         if(m_execution.ExecuteSell(lots, sl, tp, "SCALP_SELL"))
         {
            m_cooldown.OnSellExecuted();
            m_logger.Trade(_Symbol, "SELL", "EMA_PULLBACK",
                          m_indicators.EmaFastM5[1], m_indicators.EmaSlowM5[1],
                          m_indicators.RsiM1[1], m_indicators.AdxMainM5[1],
                          m_indicators.AtrM1[1], m_spread.GetSpread(),
                          lots, AccountInfoDouble(ACCOUNT_MARGIN_LEVEL), 0, 0);
         }
      }
   }

   void OnTradeProcess()
   {
      // Check last closed trade for drawdown guard
      static int lastDeals = 0;
      int totalDeals = HistoryDealsTotal();

      if(totalDeals > lastDeals)
      {
         // Look at last deal
         if(HistorySelect(0, TimeCurrent()))
         {
            int deals = HistoryDealsTotal();
            if(deals > 0)
            {
               ulong dealTicket = HistoryDealGetTicket(deals - 1);
               if(dealTicket > 0)
               {
                  if(HistoryDealGetInteger(dealTicket, DEAL_MAGIC) == (long)InpMagic &&
                     HistoryDealGetString(dealTicket, DEAL_SYMBOL) == _Symbol)
                  {
                     ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
                     if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY)
                     {
                        double profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT) +
                                        HistoryDealGetDouble(dealTicket, DEAL_SWAP) +
                                        HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
                        m_drawdown.OnTradeClosed(profit);
                     }
                  }
               }
            }
         }
         lastDeals = totalDeals;
      }
   }
};

//====================================================================
// GLOBAL EA INSTANCE
//====================================================================
CExpertAdvisor g_EA;

//====================================================================
// MT5 EVENT HANDLERS
//====================================================================
int OnInit()
{
   if(!g_EA.OnInitialize())
      return INIT_FAILED;
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   g_EA.OnDeinitialize();
}

void OnTick()
{
   g_EA.OnTickProcess();
   g_EA.OnTradeProcess();
}
//+------------------------------------------------------------------+
