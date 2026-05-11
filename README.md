# InstitutionalScalper EA

An institutional-grade, fully standalone Forex scalping Expert Advisor for MetaTrader 5, written in pure native MQL5.

## Key Properties

- **Single file** — entire EA in `Experts/InstitutionalScalper.mq5`.
- **Zero external dependencies** — no `#include`, no DLLs, no Python, no web requests, no external indicators.
- **Native MT5 indicators only** — `iMA`, `iRSI`, `iADX`, `iATR`, `CopyTickVolume`.
- **OOP architecture** — modular engines (Market Structure, Signal, Volatility, Spread, Session, Risk, Stop Loss, Position Manager, Drawdown Guard, Execution, Logger).

## Strategy Summary

EMA-pullback trend-following scalping with multi-timeframe confirmation:

| Stage | Logic |
|---|---|
| **H1 bias** | Price must be on the correct side of EMA200 (optional). |
| **M5 trend** | EMA9 vs EMA21 alignment + EMA21 slope + ADX > 20 + N closes the right side. |
| **M1 trigger** | Pullback into EMA9/EMA21 zone + RSI cross 50 + volume up + bullish/bearish price action (pin / engulfing / rejection wick). |
| **Volatility gate** | ATR must be inside healthy band (configurable min/max multipliers of recent ATR). |
| **Spread gate** | Per-symbol max spread; spike detector pauses after N spikes in window. |
| **Session gate** | London 07–11 UTC + New York 13–17 UTC. Blocks Sunday open, Friday late, Saturday. |

## Risk & Position Management

- Fixed-fractional sizing at configurable % of balance (default 1%).
- Per-symbol broker constraints (`SYMBOL_VOLUME_MIN/MAX/STEP`, `SYMBOL_TRADE_TICK_VALUE/SIZE`).
- Max positions tiered by balance: $10–20 → 1, $20–50 → 2, $50+ → 3.
- Margin level floor 300%.
- Dynamic SL = max( ATR × N, swing low/high buffer ).
- TP = SL × R-multiple (default 1.5R).
- Break-even at 50% TP, ATR trailing from 70% TP.
- Optional partial close at 1R.
- Time-stop after N M1 bars if trade is flat.
- Daily drawdown lock (5%), consecutive-loss pause (3 losses → 2h), equity kill-switch.
- Cooldown between same-direction entries.

## Files

- `Experts/InstitutionalScalper.mq5` — the EA.

## Build

1. Copy `Experts/InstitutionalScalper.mq5` into `<MT5_Data_Folder>/MQL5/Experts/`.
2. Open in MetaEditor and press F7 to compile (no includes required).
3. Drag onto an EURUSD / GBPUSD / USDJPY M1 chart in MT5.

## Backtest Recommendations

- Symbol: EURUSD (recommended)
- Timeframe: M1
- Modeling: Every tick based on real ticks
- Starting deposit: $10–$100
- Spread: Use real ticks (do NOT use "current")
- Period: at least 6–12 months for statistical significance

## Restrictions (Hard-Coded)

The EA does **not** implement, and refuses to enable:

- Martingale
- Grid
- Hedging
- Recovery / averaging-down
- Overtrading (cooldown enforced)
- News-based logic (this is a pure technical strategy by design)
