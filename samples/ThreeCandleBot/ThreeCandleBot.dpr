{==============================================================================}
{                                                                              }
{  MetaTrader4D - ThreeCandleBot sample                                        }
{                                                                              }
{  Runs forever. Every few seconds it asks MT5 for the last closed candles.    }
{  When a NEW candle has closed:                                               }
{    - last 3 candles all bullish (close > open)  ->  BUY  market order        }
{    - last 3 candles all bearish (close < open)  ->  SELL market order        }
{  Only one position per symbol (with this bot's magic number) is allowed.     }
{                                                                              }
{  !!! Educational example, NOT a profitable strategy. Use a DEMO account. !!! }
{                                                                              }
{  Created by: Shaahin Ashayeri with AI assistance                             }
{  GitHub: https://github.com/DelphiMan68/MetaTrader4D                        }
{==============================================================================}
program ThreeCandleBot;

{$APPTYPE CONSOLE}

{$IFDEF FPC}
  {$MODE delphi}{$H+}
{$ENDIF}

uses
  SysUtils,
  {$IFDEF MSWINDOWS}
  Windows,
  {$ENDIF}
  MetaTrader4D in '..\..\src\MetaTrader4D.pas';

const
  // ---- connection (must match the EA inputs InpServerHost / InpServerPort) ----
  SERVER_HOST = '127.0.0.1';
  SERVER_PORT = 9090;

  // ---- strategy settings ----
  SYMBOL_NAME     = 'EURUSD_l';   // exact symbol name of your broker
  TIMEFRAME       = 'M1';         // M1 M5 M15 M30 H1 H4 D1
  CANDLES_NEEDED  = 3;            // number of same-colour candles required
  LOT_SIZE        = 0.01;
  SL_POINTS       = 200;          // stop loss distance in points (0 = none)
  TP_POINTS       = 400;          // take profit distance in points (0 = none)
  ORDER_COMMENT   = 'ThreeCandleBot';

  // how often the candles are requested (milliseconds)
  CANDLE_REQUEST_INTERVAL_MS = 2000;

type
  TThreeCandleBot = class
  private
    FClient: TMetaTrader4DClient;
    FSymbolReady: Boolean;
    FPoint: Double;
    FDigits: Integer;
    FVolumeMin: Double;
    FBaselineDone: Boolean;
    FLastCandleTime: Int64;
    FHasPending: Boolean;
    FPendingSide: TTradeSide;
    FPendingPrice: Double;
    function Normalize(Price: Double): Double;
    procedure Say(const Msg: string);
  public
    constructor Create(AClient: TMetaTrader4DClient);
    procedure OnConnected;
    procedure AskForCandles;
    procedure HandleLog(Sender: TObject; const Msg: string);
    procedure HandleSymbolInfo(Sender: TObject; const Info: TSymbolInfoData);
    procedure HandleCandles(Sender: TObject; const Symbol, Timeframe: string;
      const Candles: TCandleArray);
    procedure HandlePositions(Sender: TObject; const Positions: TPositionArray);
    procedure HandleOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64;
      const Info: string);
  end;

var
  GStop: Boolean = False;

{ TThreeCandleBot }

constructor TThreeCandleBot.Create(AClient: TMetaTrader4DClient);
begin
  inherited Create;
  FClient := AClient;
end;

procedure TThreeCandleBot.Say(const Msg: string);
begin
  WriteLn(FormatDateTime('hh:nn:ss', Now), '  ', Msg);
end;

function TThreeCandleBot.Normalize(Price: Double): Double;
var
  P: Double;
  I: Integer;
begin
  P := 1;
  for I := 1 to FDigits do
    P := P * 10;
  Result := Round(Price * P) / P;
end;

procedure TThreeCandleBot.OnConnected;
begin
  // a fresh EA connection: forget everything and start again
  FSymbolReady := False;
  FBaselineDone := False;
  FLastCandleTime := 0;
  FHasPending := False;
  FClient.RequestSymbolInfo(SYMBOL_NAME);
  AskForCandles;
end;

procedure TThreeCandleBot.AskForCandles;
begin
  FClient.RequestCandles(SYMBOL_NAME, TIMEFRAME, CANDLES_NEEDED);
end;

procedure TThreeCandleBot.HandleLog(Sender: TObject; const Msg: string);
begin
  Say('[LOG] ' + Msg);
end;

procedure TThreeCandleBot.HandleSymbolInfo(Sender: TObject; const Info: TSymbolInfoData);
begin
  if not SameText(Info.Symbol, SYMBOL_NAME) then Exit;
  FPoint := Info.Point;
  FDigits := Info.Digits;
  FVolumeMin := Info.VolumeMin;
  FSymbolReady := FPoint > 0;
  if FSymbolReady then
    Say(Format('Symbol %s ready: point=%g digits=%d min lot=%.2f',
      [Info.Symbol, FPoint, FDigits, FVolumeMin]))
  else
    Say('Symbol info is invalid - is "' + SYMBOL_NAME + '" the exact broker symbol name?');
end;

procedure TThreeCandleBot.HandleCandles(Sender: TObject; const Symbol, Timeframe: string;
  const Candles: TCandleArray);
var
  N, I: Integer;
  AllUp, AllDown: Boolean;
  NewestTime: Int64;
begin
  if not SameText(Symbol, SYMBOL_NAME) then Exit;

  N := Length(Candles);
  if N < CANDLES_NEEDED then Exit;

  // candles are oldest first and contain only CLOSED candles
  NewestTime := Candles[N - 1].OpenTime;
  if NewestTime = FLastCandleTime then Exit;      // no new candle yet
  FLastCandleTime := NewestTime;

  if not FBaselineDone then
  begin
    // the first answer after connecting is only a starting point:
    // we never trade on candles that closed before the bot was started
    FBaselineDone := True;
    Say('Baseline candle stored, waiting for the next closed candle...');
    Exit;
  end;

  AllUp := True;
  AllDown := True;
  for I := N - CANDLES_NEEDED to N - 1 do
  begin
    if Candles[I].Close <= Candles[I].Open then AllUp := False;
    if Candles[I].Close >= Candles[I].Open then AllDown := False;   // doji = no colour
  end;

  Say(Format('New candle closed. O=%.5f H=%.5f L=%.5f C=%.5f  bullish x%d: %s  bearish x%d: %s',
    [Candles[N - 1].Open, Candles[N - 1].High, Candles[N - 1].Low, Candles[N - 1].Close,
     CANDLES_NEEDED, BoolToStr(AllUp, True), CANDLES_NEEDED, BoolToStr(AllDown, True)]));

  if not (AllUp or AllDown) then Exit;

  if not FSymbolReady then
  begin
    Say('Signal ignored: symbol info has not been received yet.');
    Exit;
  end;

  if AllUp then FPendingSide := tsBuy else FPendingSide := tsSell;
  FPendingPrice := Candles[N - 1].Close;
  FHasPending := True;

  // first make sure we do not already have a position, the decision is
  // taken in HandlePositions when the answer arrives
  FClient.RequestPositions;
end;

procedure TThreeCandleBot.HandlePositions(Sender: TObject; const Positions: TPositionArray);
var
  I: Integer;
  SL, TP: Double;
begin
  if not FHasPending then Exit;
  FHasPending := False;

  for I := 0 to High(Positions) do
    if SameText(Positions[I].Symbol, SYMBOL_NAME) and
       (Positions[I].MagicNumber = FClient.MagicNumber) then
    begin
      Say(Format('Signal skipped: position #%d is already open.', [Positions[I].Ticket]));
      Exit;
    end;

  if LOT_SIZE < FVolumeMin then
  begin
    Say(Format('Signal skipped: LOT_SIZE %.2f is below the minimum lot %.2f.',
      [LOT_SIZE, FVolumeMin]));
    Exit;
  end;

  SL := 0;
  TP := 0;
  if FPendingSide = tsBuy then
  begin
    if SL_POINTS > 0 then SL := Normalize(FPendingPrice - SL_POINTS * FPoint);
    if TP_POINTS > 0 then TP := Normalize(FPendingPrice + TP_POINTS * FPoint);
    Say(Format('3 bullish candles -> BUY %.2f %s  SL=%.5f TP=%.5f', [LOT_SIZE, SYMBOL_NAME, SL, TP]));
  end
  else
  begin
    if SL_POINTS > 0 then SL := Normalize(FPendingPrice + SL_POINTS * FPoint);
    if TP_POINTS > 0 then TP := Normalize(FPendingPrice - TP_POINTS * FPoint);
    Say(Format('3 bearish candles -> SELL %.2f %s  SL=%.5f TP=%.5f', [LOT_SIZE, SYMBOL_NAME, SL, TP]));
  end;

  FClient.SendMarketOrder(SYMBOL_NAME, FPendingSide, LOT_SIZE, SL, TP, ORDER_COMMENT);
end;

procedure TThreeCandleBot.HandleOrderResult(Sender: TObject; Success: Boolean;
  Ticket: Int64; const Info: string);
begin
  if Success then
    Say(Format('ORDER OK     ticket=%d  (%s)', [Ticket, Info]))
  else
    Say(Format('ORDER FAILED ticket=%d  (%s)', [Ticket, Info]));
end;

{$IFDEF MSWINDOWS}
// Ctrl+C / closing the console window -> leave the main loop cleanly
function ConsoleHandler(CtrlType: DWORD): BOOL; stdcall;
begin
  GStop := True;
  Result := True;
end;
{$ENDIF}

var
  Client: TMetaTrader4DClient;
  Bot: TThreeCandleBot;
  WasConnected: Boolean;
  LastRequest: TDateTime;
begin
  {$IFDEF MSWINDOWS}
  SetConsoleCtrlHandler(@ConsoleHandler, True);
  {$ENDIF}

  Client := TMetaTrader4DClient.Create(SERVER_HOST, SERVER_PORT);
  Bot := TThreeCandleBot.Create(Client);
  try
    Client.OnLog := Bot.HandleLog;
    Client.OnSymbolInfo := Bot.HandleSymbolInfo;
    Client.OnCandles := Bot.HandleCandles;
    Client.OnPositions := Bot.HandlePositions;
    Client.OnOrderResult := Bot.HandleOrderResult;

    if not Client.Listen then
    begin
      WriteLn('Cannot start the server. Is another program using port ', SERVER_PORT, '?');
      Exit;
    end;

    WriteLn('ThreeCandleBot is running on ', SYMBOL_NAME, ' ', TIMEFRAME,
      '. Attach the MetaTrader4D_Bridge EA in MT5. Press Ctrl+C to stop.');

    WasConnected := False;
    LastRequest := 0;

    while not GStop do
    begin
      // accepts the EA, reads its answers and fires the events above;
      // when idle it simply waits up to 50 ms, so the loop does not burn CPU
      Client.Poll(50);

      if Client.Connected then
      begin
        if not WasConnected then
        begin
          WasConnected := True;
          LastRequest := Now;
          Bot.OnConnected;
        end
        else if (Now - LastRequest) * 86400000.0 >= CANDLE_REQUEST_INTERVAL_MS then
        begin
          LastRequest := Now;
          Bot.AskForCandles;
        end;
      end
      else
        // EA closed or MT5 restarted: keep listening, the EA reconnects by itself
        WasConnected := False;
    end;

    WriteLn('Stopping...');
    Client.Disconnect;
  finally
    Bot.Free;
    Client.Free;
  end;
end.
