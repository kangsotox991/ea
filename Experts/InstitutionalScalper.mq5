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
input bool     InpUseH1Filter     = false;    // Use H1 EMA200 filter (default off)
input int      InpH1EmaPeriod     = 200;      // H1 EMA Period

//--- Entry Signals (M1)
input group "=== Entry Signals (M1) ==="
input int      InpRsiPeriod       = 14;       // RSI Period
input double   InpRsiBuyLevel     = 52.0;     // RSI Buy threshold
input double   InpRsiSellLevel    = 48.0;     // RSI Sell threshold
input int      InpRsiCrossLookback = 5;       // RSI cross 50 lookback bars
input bool     InpRsiRequireCross = false;    // Require RSI cross 50 in lookback (else just level)
input double   InpPinWickRatio    = 1.5;      // Pin bar wick/body ratio
input double   InpPullbackAtrMult = 0.5;      // Pullback tolerance around EMA9 (xATR)
input bool     InpRequirePriceAction = false; // Require PA pattern (false = volume + RSI suffices)
input bool     InpRequireVolumeUp = true;     // Require tick volume > previous bar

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
input int      InpLondonStart     = 7;        // London start (hour UTC)
input int      InpLondonEnd       = 11;       // London end (hour UTC)
input int      InpNewYorkStart    = 13;       // New York start (hour UTC)
input int      InpNewYorkEnd      = 17;       // New York end (hour UTC)
input bool     InpBlockFriday     = true;     // Block Friday final 2 hours
input bool     InpBlockSunday     = true;     // Block Sunday open

//--- Risk Management
input group "=== Risk Management ==="
input double   InpRiskPercent     = 1.0;      // Risk per trade (% balance)
input double   InpMinMarginLevel  = 300.0;    // Min margin level (%) to trade
input double   InpSlAtrMult       = 1.0;      // SL = ATR * multiplier
input double   InpTpAtrMult      = 1.5;      // TP = ATR * multiplier
input double   InpMinRR           = 1.5;      // Minimum risk:reward

//--- Position Management
input group "=== Position Management ==="
input double   InpBePct           = 50.0;     // Move SL to BE at % of TP
input double   InpTrailStartPct   = 70.0;     // Trailing starts at % of TP
input double   InpTrailAtrMult    = 0.5;      // Trailing ATR multiplier
input bool     InpUsePartialClose = true;     // Partial close at 1R
input double   InpPartialPct      = 50.0;     // Partial close %
input int      InpTimeStopBars    = 30;       // Time-stop (M1 bars, 0=off)

//--- Drawdown Protection
input group "=== Drawdown Protection ==="
input double   InpDailyMaxDD      = 5.0;      // Daily drawdown limit (%)
input int      InpConsecLossPause = 3;        // Consecutive losses to pause
input int      InpLossPauseMin    = 120;      // Pause after consec losses (min)
input double   InpEquityKillPct   = 95.0;     // Equity kill % (force close below)

//--- Cooldown
input group "=== Cooldown ==="
input int      InpCooldownMin     = 5;        // Cooldown between same-dir trades (min)

//--- Execution
input group "=== Execution ==="
input int      InpSlippage        = 10;       // Max slippage (points)
input int      InpMaxRetries      = 3;        // Order retry attempts
input ulong    InpMagic           = 20240101; // EA magic number

//--- Debug
input group "=== Debug ==="
input bool     InpDebugMode       = false;    // Verbose journal logging
input bool     InpDebugSkipReasons = false;   // Log reason for each skipped entry (very verbose)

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

      int hour = dt.hour;

      // London session
      if(hour >= InpLondonStart && hour < InpLondonEnd)
         return true;

      // New York session
      if(hour >= InpNewYorkStart && hour < InpNewYorkEnd)
         return true;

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
   // M5 indicators
   int m_hEmaFastM5;
   int m_hEmaSlowM5;
   int m_hAdxM5;
   int m_hAtrM5;

   // M1 indicators
   int m_hEmaFastM1;
   int m_hEmaSlowM1;
   int m_hRsiM1;
   int m_hAtrM1;

   // H1 indicator
   int m_hEmaH1;

public:
   double EmaFastM5[], EmaSlowM5[];
   double AdxMainM5[], AdxPlusM5[], AdxMinusM5[];
   double AtrM5[];
   double EmaFastM1[], EmaSlowM1[];
   double RsiM1[];
   double AtrM1[];
   double EmaH1[];

   CIndicators()
   {
      m_hEmaFastM5 = INVALID_HANDLE;
      m_hEmaSlowM5 = INVALID_HANDLE;
      m_hAdxM5     = INVALID_HANDLE;
      m_hAtrM5     = INVALID_HANDLE;
      m_hEmaFastM1 = INVALID_HANDLE;
      m_hEmaSlowM1 = INVALID_HANDLE;
      m_hRsiM1     = INVALID_HANDLE;
      m_hAtrM1     = INVALID_HANDLE;
      m_hEmaH1     = INVALID_HANDLE;
   }

   bool Init()
   {
      // M5
      m_hEmaFastM5 = iMA(_Symbol, PERIOD_M5, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEmaSlowM5 = iMA(_Symbol, PERIOD_M5, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hAdxM5     = iADX(_Symbol, PERIOD_M5, InpAdxPeriod);
      m_hAtrM5     = iATR(_Symbol, PERIOD_M5, InpAtrPeriod);

      // M1
      m_hEmaFastM1 = iMA(_Symbol, PERIOD_M1, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEmaSlowM1 = iMA(_Symbol, PERIOD_M1, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hRsiM1     = iRSI(_Symbol, PERIOD_M1, InpRsiPeriod, PRICE_CLOSE);
      m_hAtrM1     = iATR(_Symbol, PERIOD_M1, InpAtrPeriod);

      // H1
      if(InpUseH1Filter)
         m_hEmaH1 = iMA(_Symbol, PERIOD_H1, InpH1EmaPeriod, 0, MODE_EMA, PRICE_CLOSE);

      // Validate
      if(m_hEmaFastM5 == INVALID_HANDLE || m_hEmaSlowM5 == INVALID_HANDLE ||
         m_hAdxM5 == INVALID_HANDLE || m_hAtrM5 == INVALID_HANDLE ||
         m_hEmaFastM1 == INVALID_HANDLE || m_hEmaSlowM1 == INVALID_HANDLE ||
         m_hRsiM1 == INVALID_HANDLE || m_hAtrM1 == INVALID_HANDLE)
         return false;

      if(InpUseH1Filter && m_hEmaH1 == INVALID_HANDLE)
         return false;

      return true;
   }

   bool Update()
   {
      // Set as series
      ArraySetAsSeries(EmaFastM5, true);
      ArraySetAsSeries(EmaSlowM5, true);
      ArraySetAsSeries(AdxMainM5, true);
      ArraySetAsSeries(AdxPlusM5, true);
      ArraySetAsSeries(AdxMinusM5, true);
      ArraySetAsSeries(AtrM5, true);
      ArraySetAsSeries(EmaFastM1, true);
      ArraySetAsSeries(EmaSlowM1, true);
      ArraySetAsSeries(RsiM1, true);
      ArraySetAsSeries(AtrM1, true);
      ArraySetAsSeries(EmaH1, true);

      int need = InpTrendBars + 5;

      if(CopyBuffer(m_hEmaFastM5, 0, 0, need, EmaFastM5) < need) return false;
      if(CopyBuffer(m_hEmaSlowM5, 0, 0, need, EmaSlowM5) < need) return false;
      if(CopyBuffer(m_hAdxM5, 0, 0, need, AdxMainM5)     < need) return false;
      if(CopyBuffer(m_hAdxM5, 1, 0, need, AdxPlusM5)     < need) return false;
      if(CopyBuffer(m_hAdxM5, 2, 0, need, AdxMinusM5)    < need) return false;
      if(CopyBuffer(m_hAtrM5, 0, 0, need, AtrM5)         < need) return false;

      int needM1 = MathMax(InpAtrBaselineBars + 5,
                           MathMax(InpRsiCrossLookback + 3, 10));
      if(CopyBuffer(m_hEmaFastM1, 0, 0, needM1, EmaFastM1) < needM1) return false;
      if(CopyBuffer(m_hEmaSlowM1, 0, 0, needM1, EmaSlowM1) < needM1) return false;
      if(CopyBuffer(m_hRsiM1, 0, 0, needM1, RsiM1)         < needM1) return false;
      if(CopyBuffer(m_hAtrM1, 0, 0, needM1, AtrM1)         < needM1) return false;

      if(InpUseH1Filter)
      {
         if(CopyBuffer(m_hEmaH1, 0, 0, 3, EmaH1) < 3) return false;
      }

      return true;
   }

   void Deinit()
   {
      if(m_hEmaFastM5 != INVALID_HANDLE) IndicatorRelease(m_hEmaFastM5);
      if(m_hEmaSlowM5 != INVALID_HANDLE) IndicatorRelease(m_hEmaSlowM5);
      if(m_hAdxM5     != INVALID_HANDLE) IndicatorRelease(m_hAdxM5);
      if(m_hAtrM5     != INVALID_HANDLE) IndicatorRelease(m_hAtrM5);
      if(m_hEmaFastM1 != INVALID_HANDLE) IndicatorRelease(m_hEmaFastM1);
      if(m_hEmaSlowM1 != INVALID_HANDLE) IndicatorRelease(m_hEmaSlowM1);
      if(m_hRsiM1     != INVALID_HANDLE) IndicatorRelease(m_hRsiM1);
      if(m_hAtrM1     != INVALID_HANDLE) IndicatorRelease(m_hAtrM1);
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
// CLASS: CSignalEngine - Entry Signal Confirmation (M1)
//====================================================================
class CSignalEngine
{
private:
   CIndicators *m_ind;

   bool IsBullishPinBar(const MqlRates &rate)
   {
      double body = MathAbs(rate.close - rate.open);
      double lowerWick = MathMin(rate.open, rate.close) - rate.low;
      if(body <= 0) body = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      return (lowerWick / body >= InpPinWickRatio && rate.close > rate.open);
   }

   bool IsBearishPinBar(const MqlRates &rate)
   {
      double body = MathAbs(rate.close - rate.open);
      double upperWick = rate.high - MathMax(rate.open, rate.close);
      if(body <= 0) body = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      return (upperWick / body >= InpPinWickRatio && rate.close < rate.open);
   }

   bool IsBullishEngulfing(const MqlRates &prev, const MqlRates &curr)
   {
      return (prev.close < prev.open &&       // prev bearish
              curr.close > curr.open &&        // curr bullish
              curr.close > prev.open &&        // engulfs
              curr.open <= prev.close);
   }

   bool IsBearishEngulfing(const MqlRates &prev, const MqlRates &curr)
   {
      return (prev.close > prev.open &&       // prev bullish
              curr.close < curr.open &&        // curr bearish
              curr.close < prev.open &&        // engulfs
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

public:
   CSignalEngine() : m_ind(NULL) {}
   void Init(CIndicators *ind) { m_ind = ind; }

   ENUM_SIGNAL GetSignal(ENUM_TREND_DIR trend)
   {
      if(m_ind == NULL || trend == TREND_NONE)
         return SIGNAL_NONE;

      MqlRates m1Rates[];
      ArraySetAsSeries(m1Rates, true);
      int copied = CopyRates(_Symbol, PERIOD_M1, 0, 10, m1Rates);
      if(copied < 5) return SIGNAL_NONE;

      // Get tick volumes
      long volumes[];
      ArraySetAsSeries(volumes, true);
      if(CopyTickVolume(_Symbol, PERIOD_M1, 0, 5, volumes) < 3)
         return SIGNAL_NONE;

      double atrM1 = (ArraySize(m_ind.AtrM1) > 1) ? m_ind.AtrM1[1] : 0;
      double tolerance = atrM1 * InpPullbackAtrMult;

      if(trend == TREND_BULLISH)
      {
         // Step 2: Pullback — price within tolerance of EMA9 OR between EMA9 and EMA21.
         double price   = m1Rates[1].close;
         double emaFast = m_ind.EmaFastM1[1];
         double emaSlow = m_ind.EmaSlowM1[1];
         bool nearEmaFast = (MathAbs(price - emaFast) <= tolerance);
         bool betweenEmas = (price >= MathMin(emaFast, emaSlow) &&
                             price <= MathMax(emaFast, emaSlow));
         bool inPullback  = nearEmaFast || betweenEmas;
         if(!inPullback) { LogSkip("buy: not in pullback zone"); return SIGNAL_NONE; }

         // Step 3: RSI — level OR cross, depending on config.
         bool rsiOk = (m_ind.RsiM1[1] >= InpRsiBuyLevel);
         if(InpRsiRequireCross)
            rsiOk = rsiOk && RsiCrossedAbove50();
         else
            rsiOk = rsiOk || RsiCrossedAbove50();
         if(!rsiOk) { LogSkip("buy: RSI condition fail"); return SIGNAL_NONE; }

         // Volume confirmation (optional)
         if(InpRequireVolumeUp && volumes[1] <= volumes[2])
         { LogSkip("buy: volume not increasing"); return SIGNAL_NONE; }

         // Step 4: Price action (optional)
         if(InpRequirePriceAction)
         {
            bool pa = IsBullishPinBar(m1Rates[1]) ||
                      IsBullishEngulfing(m1Rates[2], m1Rates[1]) ||
                      (m1Rates[1].close > m1Rates[1].open &&
                       (MathMin(m1Rates[1].open, m1Rates[1].close) - m1Rates[1].low) >
                       MathAbs(m1Rates[1].close - m1Rates[1].open));
            if(!pa) { LogSkip("buy: no price action"); return SIGNAL_NONE; }
         }

         return SIGNAL_BUY;
      }

      if(trend == TREND_BEARISH)
      {
         double price   = m1Rates[1].close;
         double emaFast = m_ind.EmaFastM1[1];
         double emaSlow = m_ind.EmaSlowM1[1];
         bool nearEmaFast = (MathAbs(price - emaFast) <= tolerance);
         bool betweenEmas = (price >= MathMin(emaFast, emaSlow) &&
                             price <= MathMax(emaFast, emaSlow));
         bool inPullback  = nearEmaFast || betweenEmas;
         if(!inPullback) { LogSkip("sell: not in pullback zone"); return SIGNAL_NONE; }

         bool rsiOk = (m_ind.RsiM1[1] <= InpRsiSellLevel);
         if(InpRsiRequireCross)
            rsiOk = rsiOk && RsiCrossedBelow50();
         else
            rsiOk = rsiOk || RsiCrossedBelow50();
         if(!rsiOk) { LogSkip("sell: RSI condition fail"); return SIGNAL_NONE; }

         if(InpRequireVolumeUp && volumes[1] <= volumes[2])
         { LogSkip("sell: volume not increasing"); return SIGNAL_NONE; }

         if(InpRequirePriceAction)
         {
            bool pa = IsBearishPinBar(m1Rates[1]) ||
                      IsBearishEngulfing(m1Rates[2], m1Rates[1]) ||
                      (m1Rates[1].close < m1Rates[1].open &&
                       (m1Rates[1].high - MathMax(m1Rates[1].open, m1Rates[1].close)) >
                       MathAbs(m1Rates[1].close - m1Rates[1].open));
            if(!pa) { LogSkip("sell: no price action"); return SIGNAL_NONE; }
         }

         return SIGNAL_SELL;
      }

      return SIGNAL_NONE;
   }

private:
   void LogSkip(string reason)
   {
      if(InpDebugSkipReasons)
         Print("[SCALPER][SKIP][SIGNAL] ", reason);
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
      datetime barTime = iTime(_Symbol, PERIOD_M1, 0);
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

      // Get M5 trend
      ENUM_TREND_DIR trend = m_structure.GetTrend();
      if(trend == TREND_NONE) { LogSkip("no M5 trend"); return; }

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

         double slPoints = (entryPrice - sl) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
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

         double slPoints = (sl - entryPrice) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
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
