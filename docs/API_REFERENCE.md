# MetaTrader4D API Reference

Created by **Shaahin Ashayeri with AI assistance**  
Repository: [https://github.com/DelphiMan68/MetaTrader4D](https://github.com/DelphiMan68/MetaTrader4D)  
Version: **1.21**

## Data Structures

### `TCandleData`
```pascal
type
  TCandleData = record
    OpenTime: Int64;
    Open, High, Low, Close: Double;
    TickVolume: Int64;
  end;
  TCandleArray = array of TCandleData;
```

### `TAccountInfoData`
```pascal
type
  TAccountInfoData = record
    AccountNumber: Int64;
    Balance: Double;
    Equity: Double;
    Margin: Double;
    MarginFree: Double;
    MarginLevel: Double;
    Leverage: Integer;
    Currency: string;
  end;
```

### `TPositionData`
```pascal
type
  TPositionData = record
    Ticket: Int64;
    Symbol: string;
    PositionType: string; // 'BUY' or 'SELL'
    Volume: Double;
    PriceOpen: Double;
    PriceCurrent: Double;
    StopLoss: Double;
    TakeProfit: Double;
    Profit: Double;
    Swap: Double;
    MagicNumber: Int64;
    Comment: string;
  end;
  TPositionArray = array of TPositionData;
```

### `TSymbolInfoData`
```pascal
type
  TSymbolInfoData = record
    Symbol: string;
    Digits: Integer;
    Spread: Integer;
    Point: Double;
    TickSize: Double;
    TickValue: Double;
    VolumeMin: Double;
    VolumeMax: Double;
    VolumeStep: Double;
  end;
```

## Class: `TMetaTrader4DClient`

### Constructor
```pascal
constructor Create(const AHost: string = '127.0.0.1'; APort: Word = 9090);
```

### Core Methods
- `function Listen: Boolean;` - Starts the TCP server on `Host:Port`; the MT5 EA (TCP client) connects to it. `Connect` is kept as an alias.
- `function WaitForClient(TimeoutMs: Integer = 30000): Boolean;` - Polls until the EA has connected (or the timeout expires).
- `procedure Disconnect;` - Drops the EA and stops listening.
- `procedure Poll(TimeoutMs: Integer = 50);` - Accepts the EA connection and processes incoming packets (blocks up to `TimeoutMs` ms when idle).
- Properties: `Listening` (server running), `Connected` (EA attached).
- Candles are delivered oldest first; the still-forming candle is not included.
- `function RequestPrice(const Symbol: string): Boolean;` - Requests price tick updates.
- `function RequestCandles(const Symbol, Timeframe: string; Count: Integer = 50): Boolean;` - Requests OHLCV candles (`M1`..`D1`).
- `function RequestAccountInfo: Boolean;` - Requests balance, equity, margin & leverage.
- `function RequestPositions: Boolean;` - Requests all current open trade positions.
- `function RequestSymbolInfo(const Symbol: string): Boolean;` - Requests symbol specs (Point, Lot limits, Spread).
- `function SendMarketOrder(const Symbol: string; Side: TTradeSide; Volume: Double; StopLoss: Double = 0; TakeProfit: Double = 0; const Comment: string = 'MetaTrader4D'): Boolean;` - Opens a market trade.
- `function ModifyPosition(Ticket: Int64; StopLoss, TakeProfit: Double): Boolean;` - Updates SL/TP of an active position.
- `function ClosePosition(Ticket: Int64; const Symbol: string = ''; Volume: Double = 0): Boolean;` - Closes active position.

### Events
- `property OnLog: TMTLogEvent`
- `property OnTick: TMTTickEvent`
- `property OnCandles: TMTCandlesEvent`
- `property OnAccountInfo: TMTAccountInfoEvent`
- `property OnPositions: TMTPositionsEvent`
- `property OnSymbolInfo: TMTSymbolInfoEvent`
- `property OnOrderResult: TMTOrderEvent`


---

[📡 free trading signals — daily picks](https://194-242-56-10.sslip.io/m/gh)
