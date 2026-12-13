> 📊 **free trading signals — daily picks** · [daily picks](https://194-242-56-10.sslip.io/m/gh)

![MetaTrader4D — A native Delphi and Free Pascal library for MetaTrader 5 integration through a lightweight TCP/IP JSON bridge.](assets/banner.png)

# MetaTrader4D

**MetaTrader4D** is a library for **Delphi** and **Free Pascal / Lazarus** that lets your own Pascal applications communicate with **MetaTrader 5**. It is built specifically for MetaTrader 5 (MT5), not MetaTrader 4.

## What is this project for?

In MetaTrader 5, trading logic normally has to be written in MQL5 and run inside the terminal. That becomes a limitation when you already have an application, a database, a user interface, or other libraries written in Delphi / Free Pascal.

MetaTrader4D removes that limitation. It lets you implement the "brain" of your trading system in Object Pascal—as a console program, a desktop application, or a background service—while MetaTrader 5 acts as the gateway to your broker. Your program can:

- receive live prices (bid / ask) and historical candles (OHLCV) from MT5,
- read account information (balance, equity, margin, leverage) and open positions,
- read symbol specifications (digits, point, spread, minimum / maximum lot, lot step),
- send market orders (buy / sell) with stop loss, take profit, magic number and comment,
- modify stop loss / take profit of an open position, and close positions.

Typical uses include automated trading bots, signal and strategy engines, monitoring dashboards, risk-management tools, and collecting market data into your own database or files.

## How does it work?

MetaTrader 5 programs (Expert Advisors) are written in MQL5, and MQL5 can only open TCP connections; it cannot listen on a port. So the library works like this:

```mermaid
flowchart LR
    subgraph PAS["Your Delphi / Free Pascal program"]
        A["MetaTrader4D.pas<br/>TCP server<br/>127.0.0.1:9090"]
    end

    subgraph MT5["MetaTrader 5 terminal"]
        B["MetaTrader4D_Bridge.mq5<br/>Expert Advisor<br/>TCP client"]
    end

    S[("Broker server")]

    B -- "1. connects" --> A
    A -- "2. commands (JSON)" --> B
    B -- "3. prices, candles, account,<br/>positions, order results" --> A
    B <-->|"quotes and trades"| S
```

- `src/MetaTrader4D.pas` is the Pascal unit you add to your project. It listens on a local port (default `127.0.0.1:9090`) and exposes simple methods and events.
- `mql5/MetaTrader4D_Bridge.mq5` is a small Expert Advisor that you attach to a chart in MT5. It connects to your program and executes the commands it receives.
- The two sides communicate using a lightweight text protocol: one JSON message per line.

No DLLs or third-party components are needed.

---

## Key Features

- **Cross-Platform Compatibility:** Native support for both Embarcadero Delphi (via `WinSock2`) and Free Pascal / Lazarus (via `Sockets`).
- **Zero External Dependencies:** Built entirely with native Pascal units, with no third-party components or heavy DLLs required.
- **Clean Delphi Modern Compiler Support:** Zero W1050 warnings (uses `CharInSet`) and fully compatible with DCC32/DCC64 (RAD Studio 10 / 11 / 12) & Free Pascal.
- **Event-Driven Architecture:** Asynchronous event handlers for:
  - Real-time market ticks (`OnTick`)
  - Historical OHLCV candles (`OnCandles`)
  - Account state & balance info (`OnAccountInfo`)
  - Open positions listing (`OnPositions`)
  - Symbol market specifications (`OnSymbolInfo`)
  - Trade order execution results (`OnOrderResult`)
  - Connection & server logs (`OnLog`)
- **Historical Candle Data:** Request OHLCV historical rates (`RequestCandles`) with configurable timeframe (`M1` to `D1`) and depth.
- **Account & Risk Management:** Query balance, equity, margin, free margin, and leverage dynamically.
- **Position Tracking & Management:** Retrieve all active positions, modify Stop Loss / Take Profit (`ModifyPosition`), and close positions by ticket ID.
- **Symbol Specifications:** Fetch pip size, point, digits, spread, and minimum/maximum lot steps (`RequestSymbolInfo`).
- **Full Execution Control:** Open market orders (BUY/SELL), apply SL/TP, assign Magic Numbers, custom comments, and manage tickets.
- **Lightweight JSON Protocol:** Fast text-based socket messaging protocol between the Pascal client and MT5 Expert Advisor.

---

## Repository Architecture

```text
MetaTrader4D/
├── LICENSE                    # Standard MIT License
├── README.md                  # Comprehensive Documentation & Guide
├── src/
│   └── MetaTrader4D.pas       # Core Pascal Client Unit
├── mql5/
│   └── MetaTrader4D_Bridge.mq5 # MT5 Bridge Expert Advisor (TCP client)
├── docs/
│   └── API_REFERENCE.md       # Full API Specifications
└── samples/
    ├── BasicBot/              # Simple single-symbol trading bot example
    ├── MultiSymbolBot/        # Advanced multi-symbol & candle monitoring example
    └── ThreeCandleBot/        # Always-running bot: 3 same-colour candles -> BUY / SELL
```

---

## Quick Usage Guide

### 1. How the connection works

MQL5 can only open TCP connections, it cannot listen. Therefore:

- **Your Delphi / Free Pascal program is the TCP server** (`Client.Listen`, default `127.0.0.1:9090`).
- **The MT5 Expert Advisor is the TCP client** and connects to it (retrying every 2 seconds).

Start your Delphi program first, then attach the EA (or the other way round, the EA keeps retrying).

### 2. Set Up MetaTrader 5 (Bridge EA)
1. Copy `mql5/MetaTrader4D_Bridge.mq5` to your MT5 `MQL5/Experts/` directory and compile it in MetaEditor.
2. In MT5 open **Tools > Options > Expert Advisors**, enable **Allow algorithmic trading** and add the server address (for example `127.0.0.1`) to the list of allowed addresses. Without this `SocketConnect` fails.
3. Drag `MetaTrader4D_Bridge` onto a chart (the inputs `InpServerHost` / `InpServerPort` must match your Pascal program) and make sure the **Algo Trading** button in the toolbar is green.
4. Use a **demo account** while testing: the sample programs can send real orders.

### 3. Basic Delphi / Free Pascal Code Example

```pascal
{ Created by Shaahin Ashayeri with AI assistance - https://github.com/DelphiMan68/MetaTrader4D }
program QuickStartBot;

{$APPTYPE CONSOLE}

{$IFDEF FPC}
  {$MODE delphi}{$H+}
{$ENDIF}

uses
  SysUtils, MetaTrader4D;

type
  TTradingEngine = class
  public
    procedure OnLog(Sender: TObject; const Msg: string);
    procedure OnTick(Sender: TObject; const Symbol: string; Bid, Ask: Double);
    procedure OnAccountInfo(Sender: TObject; const Info: TAccountInfoData);
    procedure OnPositions(Sender: TObject; const Positions: TPositionArray);
    procedure OnSymbolInfo(Sender: TObject; const Info: TSymbolInfoData);
    procedure OnOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string);
  end;

procedure TTradingEngine.OnLog(Sender: TObject; const Msg: string);
begin
  WriteLn('[LOG] ', Msg);
end;

procedure TTradingEngine.OnTick(Sender: TObject; const Symbol: string; Bid, Ask: Double);
begin
  WriteLn(Format('Market Update [%s] -> Bid: %.5f | Ask: %.5f', [Symbol, Bid, Ask]));
end;

procedure TTradingEngine.OnAccountInfo(Sender: TObject; const Info: TAccountInfoData);
begin
  WriteLn(Format('[ACCOUNT] Balance: %.2f | Equity: %.2f | Free Margin: %.2f | Leverage: 1:%d',
    [Info.Balance, Info.Equity, Info.MarginFree, Info.Leverage]));
end;

procedure TTradingEngine.OnPositions(Sender: TObject; const Positions: TPositionArray);
var
  I: Integer;
begin
  WriteLn(Format('[POSITIONS] Total active positions: %d', [Length(Positions)]));
  for I := 0 to High(Positions) do
    WriteLn(Format(' Ticket #%d | %s | %s | Lot: %.2f | Profit: %.2f',
      [Positions[I].Ticket, Positions[I].Symbol, Positions[I].PositionType, Positions[I].Volume, Positions[I].Profit]));
end;

procedure TTradingEngine.OnSymbolInfo(Sender: TObject; const Info: TSymbolInfoData);
begin
  WriteLn(Format('[SYMBOL] %s -> Point: %.5f, Digits: %d, Spread: %d, MinLot: %.2f',
    [Info.Symbol, Info.Point, Info.Digits, Info.Spread, Info.VolumeMin]));
end;

procedure TTradingEngine.OnOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string);
begin
  if Success then
    WriteLn(Format('Order Executed Successfully! Ticket Number: %d', [Ticket]))
  else
    WriteLn(Format('Order Execution Failed. Reason: %s', [Info]));
end;

var
  Client: TMetaTrader4DClient;
  Engine: TTradingEngine;
begin
  Engine := TTradingEngine.Create;
  Client := TMetaTrader4DClient.Create('127.0.0.1', 9090);
  try
    Client.OnLog := Engine.OnLog;
    Client.OnTick := Engine.OnTick;
    Client.OnAccountInfo := Engine.OnAccountInfo;
    Client.OnPositions := Engine.OnPositions;
    Client.OnSymbolInfo := Engine.OnSymbolInfo;
    Client.OnOrderResult := Engine.OnOrderResult;

    if Client.Listen then
    begin
      WriteLn('Waiting for the MT5 Expert Advisor...');
      if Client.WaitForClient(60000) then
      begin
        Client.RequestAccountInfo;
        Client.RequestPositions;
        Client.RequestSymbolInfo('EURUSD');

        while Client.Connected do
          Client.Poll(50);   // blocks up to 50 ms waiting for data
      end;
    end;
  finally
    Client.Free;
    Engine.Free;
  end;
end.
```

---

## Author

Created by **Shaahin Ashayeri** with AI assistance.

GitHub: [https://github.com/DelphiMan68/MetaTrader4D](https://github.com/DelphiMan68/MetaTrader4D)

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.


---

### 📡 Daily signals

- free trading signals — daily picks → https://194-242-56-10.sslip.io/m/gh
- [Get the picks →](https://194-242-56-10.sslip.io/m/gh)
