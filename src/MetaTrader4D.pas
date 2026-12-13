{==============================================================================}
{                                                                              }
{  MetaTrader4D - MetaTrader AutoTrade Library for Delphi & Free Pascal       }
{                                                                              }
{  Created by: Shaahin Ashayeri with AI assistance                             }
{  GitHub: https://github.com/DelphiMan68/MetaTrader4D                        }
{  License: MIT License                                                        }
{                                                                              }
{==============================================================================}
unit MetaTrader4D;

{$IFDEF FPC}
  {$MODE delphi}{$H+}
{$ENDIF}

interface

uses
  SysUtils, Classes
  {$IFDEF MSWINDOWS}
  , WinSock2
  {$ELSE}
  , ctypes, Sockets, BaseUnix
  {$ENDIF};

type
  TTradeSide = (tsBuy, tsSell);

  TCandleData = record
    OpenTime: Int64;
    Open: Double;
    High: Double;
    Low: Double;
    Close: Double;
    TickVolume: Int64;
  end;

  TCandleArray = array of TCandleData;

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

  TPositionData = record
    Ticket: Int64;
    Symbol: string;
    PositionType: string;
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

  TMTLogEvent = procedure(Sender: TObject; const Msg: string) of object;
  TMTTickEvent = procedure(Sender: TObject; const Symbol: string; Bid, Ask: Double) of object;
  TMTCandlesEvent = procedure(Sender: TObject; const Symbol, Timeframe: string; const Candles: TCandleArray) of object;
  TMTAccountInfoEvent = procedure(Sender: TObject; const Info: TAccountInfoData) of object;
  TMTPositionsEvent = procedure(Sender: TObject; const Positions: TPositionArray) of object;
  TMTSymbolInfoEvent = procedure(Sender: TObject; const Info: TSymbolInfoData) of object;
  TMTOrderEvent = procedure(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string) of object;

  { TMetaTrader4DClient }
  TMetaTrader4DClient = class
  private
    FHost: string;
    FPort: Word;
    FConnected: Boolean;
    FMagicNumber: Int64;
    FRecvBuffer: AnsiString;
    FListening: Boolean;
    {$IFDEF MSWINDOWS}
    FListenSocket: TSocket;   // server socket (we wait for the MT5 EA here)
    FSocket: TSocket;         // the connected MT5 EA
    FWsaData: TWSAData;
    FWsaInitialized: Boolean;
    {$ELSE}
    FListenSocket: cint;
    FSocket: cint;
    {$ENDIF}

    FOnLog: TMTLogEvent;
    FOnTick: TMTTickEvent;
    FOnCandles: TMTCandlesEvent;
    FOnAccountInfo: TMTAccountInfoEvent;
    FOnPositions: TMTPositionsEvent;
    FOnSymbolInfo: TMTSymbolInfoEvent;
    FOnOrderResult: TMTOrderEvent;

    procedure DoLog(const Msg: string);
    function EscapeJson(const S: string): string;
    function ExtractJsonString(const Json, Key: string): string;
    function ExtractJsonFloat(const Json, Key: string): Double;
    function ExtractJsonInt64(const Json, Key: string): Int64;
    function ExtractJsonBool(const Json, Key: string): Boolean;
    procedure ParseAndTriggerCandles(const Line: string);
    procedure ParseAndTriggerAccountInfo(const Line: string);
    procedure ParseAndTriggerPositions(const Line: string);
    procedure ParseAndTriggerSymbolInfo(const Line: string);
    procedure ProcessLine(const Line: string);
    function SendRawLine(const Line: string): Boolean;
    function FloatToJson(Value: Double): string;
    procedure AcceptClient;
    procedure ReadClient;
    procedure DropClient;
  public
    constructor Create(const AHost: string = '127.0.0.1'; APort: Word = 9090);
    destructor Destroy; override;

    { The MT5 Expert Advisor is the TCP *client* (MQL5 cannot listen), so this
      library is the TCP *server*:  Listen opens the port, the EA connects to it. }
    function Listen: Boolean;
    function Connect: Boolean;               // alias of Listen (kept for compatibility)
    procedure Disconnect;                    // stops listening and drops the EA
    function WaitForClient(TimeoutMs: Integer = 30000): Boolean;
    procedure Poll(TimeoutMs: Integer = 50); // accepts the EA + reads incoming data

    function SendMarketOrder(const Symbol: string; Side: TTradeSide;
      Volume: Double; StopLoss: Double = 0; TakeProfit: Double = 0;
      const Comment: string = 'MetaTrader4D'): Boolean;

    function ModifyPosition(Ticket: Int64; StopLoss: Double; TakeProfit: Double): Boolean;
    function ClosePosition(Ticket: Int64; const Symbol: string = ''; Volume: Double = 0): Boolean;
    function RequestPrice(const Symbol: string): Boolean;
    function RequestCandles(const Symbol, Timeframe: string; Count: Integer = 50): Boolean;
    function RequestAccountInfo: Boolean;
    function RequestPositions: Boolean;
    function RequestSymbolInfo(const Symbol: string): Boolean;

    property Host: string read FHost write FHost;
    property Port: Word read FPort write FPort;
    property Listening: Boolean read FListening;
    property Connected: Boolean read FConnected;   // True while the MT5 EA is attached
    property MagicNumber: Int64 read FMagicNumber write FMagicNumber;

    property OnLog: TMTLogEvent read FOnLog write FOnLog;
    property OnTick: TMTTickEvent read FOnTick write FOnTick;
    property OnCandles: TMTCandlesEvent read FOnCandles write FOnCandles;
    property OnAccountInfo: TMTAccountInfoEvent read FOnAccountInfo write FOnAccountInfo;
    property OnPositions: TMTPositionsEvent read FOnPositions write FOnPositions;
    property OnSymbolInfo: TMTSymbolInfoEvent read FOnSymbolInfo write FOnSymbolInfo;
    property OnOrderResult: TMTOrderEvent read FOnOrderResult write FOnOrderResult;
  end;

implementation

{$IFDEF MSWINDOWS}
// Imported directly so the code does not depend on how each compiler version
// declares these functions in its WinSock2 unit.
function mt_bind(S: TSocket; Addr: Pointer; NameLen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'bind';
function mt_listen(S: TSocket; Backlog: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'listen';
function mt_accept(S: TSocket; Addr: Pointer; AddrLen: Pointer): TSocket; stdcall;
  external 'ws2_32.dll' name 'accept';
{$ENDIF}

var
  JsonFmt: TFormatSettings;   // always '.' as decimal separator

constructor TMetaTrader4DClient.Create(const AHost: string; APort: Word);
begin
  inherited Create;
  FHost := AHost;
  FPort := APort;
  FConnected := False;
  FMagicNumber := 20261207;
  FRecvBuffer := '';
  FListening := False;
  {$IFDEF MSWINDOWS}
  FListenSocket := INVALID_SOCKET;
  FSocket := INVALID_SOCKET;
  FWsaInitialized := False;
  {$ELSE}
  FListenSocket := -1;
  FSocket := -1;
  {$ENDIF}
end;

destructor TMetaTrader4DClient.Destroy;
begin
  Disconnect;
  inherited Destroy;
end;

procedure TMetaTrader4DClient.DoLog(const Msg: string);
begin
  if Assigned(FOnLog) then
    FOnLog(Self, Msg);
end;

function TMetaTrader4DClient.EscapeJson(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #9: Result := Result + '\t';
    else
      Result := Result + Ch;
    end;
  end;
end;

function TMetaTrader4DClient.ExtractJsonString(const Json, Key: string): string;
var
  SearchKey: string;
  P, StartPos, EndPos: Integer;
begin
  Result := '';
  SearchKey := '"' + Key + '"';
  P := Pos(SearchKey, Json);
  if P = 0 then Exit;
  P := Pos(':', Json, P + Length(SearchKey));
  if P = 0 then Exit;
  StartPos := Pos('"', Json, P + 1);
  if StartPos = 0 then Exit;
  Inc(StartPos);
  EndPos := StartPos;
  while (EndPos <= Length(Json)) and (Json[EndPos] <> '"') do
    Inc(EndPos);
  if EndPos <= Length(Json) then
    Result := Copy(Json, StartPos, EndPos - StartPos);
end;

function TMetaTrader4DClient.ExtractJsonFloat(const Json, Key: string): Double;
var
  SearchKey, NumStr: string;
  P, StartPos, EndPos: Integer;
begin
  Result := 0.0;
  SearchKey := '"' + Key + '"';
  P := Pos(SearchKey, Json);
  if P = 0 then Exit;
  P := Pos(':', Json, P + Length(SearchKey));
  if P = 0 then Exit;
  StartPos := P + 1;
  while (StartPos <= Length(Json)) and CharInSet(Json[StartPos], [' ', #9]) do
    Inc(StartPos);
  EndPos := StartPos;
  while (EndPos <= Length(Json)) and CharInSet(Json[EndPos], ['0'..'9', '.', '-', '+']) do
    Inc(EndPos);
  NumStr := Copy(Json, StartPos, EndPos - StartPos);
  if NumStr <> '' then
    Result := StrToFloatDef(NumStr, 0.0, JsonFmt);
end;

function TMetaTrader4DClient.ExtractJsonInt64(const Json, Key: string): Int64;
var
  SearchKey, NumStr: string;
  P, StartPos, EndPos: Integer;
begin
  Result := 0;
  SearchKey := '"' + Key + '"';
  P := Pos(SearchKey, Json);
  if P = 0 then Exit;
  P := Pos(':', Json, P + Length(SearchKey));
  if P = 0 then Exit;
  StartPos := P + 1;
  while (StartPos <= Length(Json)) and CharInSet(Json[StartPos], [' ', #9]) do
    Inc(StartPos);
  EndPos := StartPos;
  while (EndPos <= Length(Json)) and CharInSet(Json[EndPos], ['0'..'9', '-']) do
    Inc(EndPos);
  NumStr := Copy(Json, StartPos, EndPos - StartPos);
  if NumStr <> '' then
    Result := StrToInt64Def(NumStr, 0);
end;

function TMetaTrader4DClient.ExtractJsonBool(const Json, Key: string): Boolean;
var
  SearchKey, Sub: string;
  P: Integer;
begin
  Result := False;
  SearchKey := '"' + Key + '"';
  P := Pos(SearchKey, Json);
  if P = 0 then Exit;
  P := Pos(':', Json, P + Length(SearchKey));
  if P = 0 then Exit;
  Sub := LowerCase(Trim(Copy(Json, P + 1, 10)));
  Result := Pos('true', Sub) = 1;
end;

procedure TMetaTrader4DClient.ParseAndTriggerCandles(const Line: string);
var
  Sym, Tf, DataStr, ObjStr: string;
  ArrayStart, ArrayEnd, P1, P2: Integer;
  Candles: TCandleArray;
  Count: Integer;
begin
  if not Assigned(FOnCandles) then Exit;

  Sym := ExtractJsonString(Line, 'symbol');
  Tf := ExtractJsonString(Line, 'tf');

  ArrayStart := Pos('"data":[', Line);
  if ArrayStart = 0 then Exit;
  Inc(ArrayStart, 8);
  ArrayEnd := Pos(']', Line, ArrayStart);
  if ArrayEnd = 0 then ArrayEnd := Length(Line);

  DataStr := Copy(Line, ArrayStart, ArrayEnd - ArrayStart);
  SetLength(Candles, 0);
  Count := 0;

  P1 := Pos('{', DataStr);
  while P1 > 0 do
  begin
    P2 := Pos('}', DataStr, P1);
    if P2 = 0 then Break;

    ObjStr := Copy(DataStr, P1, P2 - P1 + 1);
    Inc(Count);
    SetLength(Candles, Count);
    Candles[Count - 1].OpenTime := ExtractJsonInt64(ObjStr, 'time');
    Candles[Count - 1].Open := ExtractJsonFloat(ObjStr, 'open');
    Candles[Count - 1].High := ExtractJsonFloat(ObjStr, 'high');
    Candles[Count - 1].Low := ExtractJsonFloat(ObjStr, 'low');
    Candles[Count - 1].Close := ExtractJsonFloat(ObjStr, 'close');
    Candles[Count - 1].TickVolume := ExtractJsonInt64(ObjStr, 'volume');

    P1 := Pos('{', DataStr, P2 + 1);
  end;

  FOnCandles(Self, Sym, Tf, Candles);
end;

procedure TMetaTrader4DClient.ParseAndTriggerAccountInfo(const Line: string);
var
  Info: TAccountInfoData;
begin
  if not Assigned(FOnAccountInfo) then Exit;
  Info.AccountNumber := ExtractJsonInt64(Line, 'login');
  Info.Balance := ExtractJsonFloat(Line, 'balance');
  Info.Equity := ExtractJsonFloat(Line, 'equity');
  Info.Margin := ExtractJsonFloat(Line, 'margin');
  Info.MarginFree := ExtractJsonFloat(Line, 'margin_free');
  Info.MarginLevel := ExtractJsonFloat(Line, 'margin_level');
  Info.Leverage := Trunc(ExtractJsonFloat(Line, 'leverage'));
  Info.Currency := ExtractJsonString(Line, 'currency');
  FOnAccountInfo(Self, Info);
end;

procedure TMetaTrader4DClient.ParseAndTriggerPositions(const Line: string);
var
  DataStr, ObjStr: string;
  ArrayStart, ArrayEnd, P1, P2: Integer;
  Positions: TPositionArray;
  Count: Integer;
begin
  if not Assigned(FOnPositions) then Exit;

  ArrayStart := Pos('"data":[', Line);
  if ArrayStart = 0 then Exit;
  Inc(ArrayStart, 8);
  ArrayEnd := Pos(']', Line, ArrayStart);
  if ArrayEnd = 0 then ArrayEnd := Length(Line);

  DataStr := Copy(Line, ArrayStart, ArrayEnd - ArrayStart);
  SetLength(Positions, 0);
  Count := 0;

  P1 := Pos('{', DataStr);
  while P1 > 0 do
  begin
    P2 := Pos('}', DataStr, P1);
    if P2 = 0 then Break;

    ObjStr := Copy(DataStr, P1, P2 - P1 + 1);
    Inc(Count);
    SetLength(Positions, Count);
    Positions[Count - 1].Ticket := ExtractJsonInt64(ObjStr, 'ticket');
    Positions[Count - 1].Symbol := ExtractJsonString(ObjStr, 'symbol');
    Positions[Count - 1].PositionType := ExtractJsonString(ObjStr, 'type');
    Positions[Count - 1].Volume := ExtractJsonFloat(ObjStr, 'volume');
    Positions[Count - 1].PriceOpen := ExtractJsonFloat(ObjStr, 'price_open');
    Positions[Count - 1].PriceCurrent := ExtractJsonFloat(ObjStr, 'price_current');
    Positions[Count - 1].StopLoss := ExtractJsonFloat(ObjStr, 'sl');
    Positions[Count - 1].TakeProfit := ExtractJsonFloat(ObjStr, 'tp');
    Positions[Count - 1].Profit := ExtractJsonFloat(ObjStr, 'profit');
    Positions[Count - 1].Swap := ExtractJsonFloat(ObjStr, 'swap');
    Positions[Count - 1].MagicNumber := ExtractJsonInt64(ObjStr, 'magic');
    Positions[Count - 1].Comment := ExtractJsonString(ObjStr, 'comment');

    P1 := Pos('{', DataStr, P2 + 1);
  end;

  FOnPositions(Self, Positions);
end;

procedure TMetaTrader4DClient.ParseAndTriggerSymbolInfo(const Line: string);
var
  Info: TSymbolInfoData;
begin
  if not Assigned(FOnSymbolInfo) then Exit;
  Info.Symbol := ExtractJsonString(Line, 'symbol');
  Info.Digits := Trunc(ExtractJsonFloat(Line, 'digits'));
  Info.Spread := Trunc(ExtractJsonFloat(Line, 'spread'));
  Info.Point := ExtractJsonFloat(Line, 'point');
  Info.TickSize := ExtractJsonFloat(Line, 'tick_size');
  Info.TickValue := ExtractJsonFloat(Line, 'tick_value');
  Info.VolumeMin := ExtractJsonFloat(Line, 'vol_min');
  Info.VolumeMax := ExtractJsonFloat(Line, 'vol_max');
  Info.VolumeStep := ExtractJsonFloat(Line, 'vol_step');
  FOnSymbolInfo(Self, Info);
end;

function TMetaTrader4DClient.FloatToJson(Value: Double): string;
begin
  Result := FloatToStr(Value, JsonFmt);
end;

{$IFDEF MSWINDOWS}
function TMetaTrader4DClient.Listen: Boolean;
var
  Addr: TSockAddrIn;
  IpLong: u_long;
  BindHost: string;
begin
  Result := False;
  Disconnect;

  if WSAStartup($0202, FWsaData) <> 0 then
  begin
    DoLog('WSAStartup failed.');
    Exit;
  end;
  FWsaInitialized := True;

  FListenSocket := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if FListenSocket = INVALID_SOCKET then
  begin
    DoLog('Failed to create socket.');
    Disconnect;
    Exit;
  end;

  BindHost := FHost;
  if (BindHost = '') or SameText(BindHost, 'localhost') then
    BindHost := '127.0.0.1';

  IpLong := inet_addr(PAnsiChar(AnsiString(BindHost)));
  if IpLong = INADDR_NONE then
  begin
    DoLog('Invalid bind address (use an IP such as 127.0.0.1): ' + FHost);
    Disconnect;
    Exit;
  end;

  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(FPort);
  Addr.sin_addr.S_addr := IpLong;

  if mt_bind(FListenSocket, @Addr, SizeOf(Addr)) = SOCKET_ERROR then
  begin
    DoLog(Format('Cannot bind %s:%d - is the port already in use?', [BindHost, FPort]));
    Disconnect;
    Exit;
  end;

  if mt_listen(FListenSocket, 1) = SOCKET_ERROR then
  begin
    DoLog('listen() failed.');
    Disconnect;
    Exit;
  end;

  FListening := True;
  DoLog(Format('Listening on %s:%d - waiting for the MT5 Expert Advisor...', [BindHost, FPort]));
  Result := True;
end;
{$ELSE}
function TMetaTrader4DClient.Listen: Boolean;
var
  SAddr: TInetSockAddr;
  BindHost: string;
  One: cint;
begin
  Result := False;
  Disconnect;

  FListenSocket := fpSocket(AF_INET, SOCK_STREAM, 0);
  if FListenSocket < 0 then
  begin
    DoLog('Failed to create socket.');
    Exit;
  end;

  One := 1;
  fpSetSockOpt(FListenSocket, SOL_SOCKET, SO_REUSEADDR, @One, SizeOf(One));

  BindHost := FHost;
  if (BindHost = '') or SameText(BindHost, 'localhost') then
    BindHost := '127.0.0.1';

  FillChar(SAddr, SizeOf(SAddr), 0);
  SAddr.sin_family := AF_INET;
  SAddr.sin_port := htons(FPort);
  SAddr.sin_addr := StrToNetAddr(BindHost);

  if fpBind(FListenSocket, @SAddr, SizeOf(SAddr)) < 0 then
  begin
    DoLog(Format('Cannot bind %s:%d - is the port already in use?', [BindHost, FPort]));
    Disconnect;
    Exit;
  end;

  if fpListen(FListenSocket, 1) < 0 then
  begin
    DoLog('listen() failed.');
    Disconnect;
    Exit;
  end;

  FListening := True;
  DoLog(Format('Listening on %s:%d - waiting for the MT5 Expert Advisor...', [BindHost, FPort]));
  Result := True;
end;
{$ENDIF}

function TMetaTrader4DClient.Connect: Boolean;
begin
  Result := Listen;
end;

procedure TMetaTrader4DClient.DropClient;
begin
  {$IFDEF MSWINDOWS}
  if FSocket <> INVALID_SOCKET then
  begin
    closesocket(FSocket);
    FSocket := INVALID_SOCKET;
  end;
  {$ELSE}
  if FSocket >= 0 then
  begin
    fpClose(FSocket);
    FSocket := -1;
  end;
  {$ENDIF}
  FRecvBuffer := '';
  if FConnected then
  begin
    FConnected := False;
    DoLog('MetaTrader Expert Advisor disconnected.');
  end;
end;

procedure TMetaTrader4DClient.Disconnect;
var
  WasActive: Boolean;
begin
  WasActive := FListening or FConnected;
  DropClient;
  FListening := False;
  {$IFDEF MSWINDOWS}
  if FListenSocket <> INVALID_SOCKET then
  begin
    closesocket(FListenSocket);
    FListenSocket := INVALID_SOCKET;
  end;
  if FWsaInitialized then
  begin
    WSACleanup;
    FWsaInitialized := False;
  end;
  {$ELSE}
  if FListenSocket >= 0 then
  begin
    fpClose(FListenSocket);
    FListenSocket := -1;
  end;
  {$ENDIF}
  if WasActive then
    DoLog('Stopped.');
end;

procedure TMetaTrader4DClient.AcceptClient;
begin
  // only one EA at a time: a new connection replaces the old one
  DropClient;
  {$IFDEF MSWINDOWS}
  FSocket := mt_accept(FListenSocket, nil, nil);
  if FSocket = INVALID_SOCKET then
  begin
    DoLog('accept() failed.');
    Exit;
  end;
  {$ELSE}
  FSocket := fpAccept(FListenSocket, nil, nil);
  if FSocket < 0 then
  begin
    FSocket := -1;
    DoLog('accept() failed.');
    Exit;
  end;
  {$ENDIF}
  FRecvBuffer := '';
  FConnected := True;
  DoLog('MetaTrader Expert Advisor connected.');
end;

procedure TMetaTrader4DClient.ReadClient;
var
  Buf: array[0..4095] of AnsiChar;
  BytesRead, I, Start: Integer;
  Chunk, LineA: AnsiString;
  Line: string;
begin
  {$IFDEF MSWINDOWS}
  BytesRead := recv(FSocket, Buf[0], SizeOf(Buf), 0);
  {$ELSE}
  BytesRead := fpRecv(FSocket, @Buf[0], SizeOf(Buf), 0);
  {$ENDIF}
  if BytesRead <= 0 then
  begin
    DropClient;
    Exit;
  end;

  SetString(Chunk, PAnsiChar(@Buf[0]), BytesRead);
  FRecvBuffer := FRecvBuffer + Chunk;

  if Length(FRecvBuffer) > 4 * 1024 * 1024 then   // garbage protection
  begin
    FRecvBuffer := '';
    Exit;
  end;

  Start := 1;
  I := 1;
  while I <= Length(FRecvBuffer) do
  begin
    if FRecvBuffer[I] = #10 then
    begin
      LineA := Copy(FRecvBuffer, Start, I - Start);
      Start := I + 1;
      {$IFDEF FPC}
      Line := Trim(string(LineA));
      {$ELSE}
      Line := Trim(UTF8ToString(LineA));
      {$ENDIF}
      if Line <> '' then
        ProcessLine(Line);
      // an event handler may have called Disconnect
      if not FConnected then Exit;
    end;
    Inc(I);
  end;

  if Start > 1 then
    Delete(FRecvBuffer, 1, Start - 1);
end;

function TMetaTrader4DClient.SendRawLine(const Line: string): Boolean;
var
  Payload: AnsiString;
  TotalSent, SentNow, Len: Integer;
begin
  Result := False;
  if not FConnected then
  begin
    DoLog('MetaTrader Expert Advisor is not connected.');
    Exit;
  end;

  Payload := AnsiString(UTF8Encode(Line)) + #10;
  Len := Length(Payload);
  TotalSent := 0;

  while TotalSent < Len do
  begin
    {$IFDEF MSWINDOWS}
    SentNow := WinSock2.send(FSocket, PAnsiChar(@Payload[TotalSent + 1])^, Len - TotalSent, 0);
    {$ELSE}
    {$IFDEF LINUX}
    SentNow := fpSend(FSocket, @Payload[TotalSent + 1], Len - TotalSent, MSG_NOSIGNAL);
    {$ELSE}
    SentNow := fpSend(FSocket, @Payload[TotalSent + 1], Len - TotalSent, 0);
    {$ENDIF}
    {$ENDIF}
    if SentNow <= 0 then
    begin
      DoLog('Error sending data to MetaTrader.');
      DropClient;
      Exit;
    end;
    Inc(TotalSent, SentNow);
  end;

  Result := True;
end;

function TMetaTrader4DClient.WaitForClient(TimeoutMs: Integer): Boolean;
var
  Remaining: Integer;
begin
  Remaining := TimeoutMs;
  while FListening and (not FConnected) and (Remaining > 0) do
  begin
    Poll(50);
    Dec(Remaining, 50);
  end;
  Result := FConnected;
end;

procedure TMetaTrader4DClient.Poll(TimeoutMs: Integer);
var
  ListenReady, ClientReady: Boolean;
  SelRes: Integer;
  {$IFDEF MSWINDOWS}
  ReadFds: TFDSet;
  Tv: TTimeVal;
  I: Integer;
  {$ELSE}
  ReadFds: TFDSet;
  Tv: TTimeVal;
  MaxFd: cint;
  {$ENDIF}
begin
  if not FListening then Exit;
  if TimeoutMs < 0 then TimeoutMs := 0;

  ListenReady := False;
  ClientReady := False;

  {$IFDEF MSWINDOWS}
  // fd_set filled by hand (FD_SET is declared differently by different compilers)
  ReadFds.fd_count := 1;
  ReadFds.fd_array[0] := FListenSocket;
  if FConnected then
  begin
    ReadFds.fd_array[1] := FSocket;
    ReadFds.fd_count := 2;
  end;
  Tv.tv_sec := TimeoutMs div 1000;
  Tv.tv_usec := (TimeoutMs mod 1000) * 1000;
  SelRes := select(0, @ReadFds, nil, nil, @Tv);
  if SelRes <= 0 then Exit;

  for I := 0 to Integer(ReadFds.fd_count) - 1 do
  begin
    if ReadFds.fd_array[I] = FListenSocket then
      ListenReady := True
    else if FConnected and (ReadFds.fd_array[I] = FSocket) then
      ClientReady := True;
  end;
  {$ELSE}
  fpFD_ZERO(ReadFds);
  fpFD_SET(FListenSocket, ReadFds);
  MaxFd := FListenSocket;
  if FConnected then
  begin
    fpFD_SET(FSocket, ReadFds);
    if FSocket > MaxFd then MaxFd := FSocket;
  end;
  Tv.tv_sec := TimeoutMs div 1000;
  Tv.tv_usec := (TimeoutMs mod 1000) * 1000;
  SelRes := fpSelect(MaxFd + 1, @ReadFds, nil, nil, @Tv);
  if SelRes <= 0 then Exit;

  ListenReady := fpFD_ISSET(FListenSocket, ReadFds) <> 0;
  ClientReady := FConnected and (fpFD_ISSET(FSocket, ReadFds) <> 0);
  {$ENDIF}

  if ListenReady then
  begin
    AcceptClient;
    ClientReady := False;   // the old socket is gone
  end;

  if ClientReady then
    ReadClient;
end;

procedure TMetaTrader4DClient.ProcessLine(const Line: string);
var
  MsgType, Sym, Info: string;
  Bid, Ask: Double;
  Ok: Boolean;
  Ticket: Int64;
begin
  MsgType := ExtractJsonString(Line, 'type');
  if MsgType = 'tick' then
  begin
    Sym := ExtractJsonString(Line, 'symbol');
    Bid := ExtractJsonFloat(Line, 'bid');
    Ask := ExtractJsonFloat(Line, 'ask');
    if Assigned(FOnTick) then
      FOnTick(Self, Sym, Bid, Ask);
  end
  else if MsgType = 'candles' then
    ParseAndTriggerCandles(Line)
  else if MsgType = 'account_info' then
    ParseAndTriggerAccountInfo(Line)
  else if MsgType = 'positions' then
    ParseAndTriggerPositions(Line)
  else if MsgType = 'symbol_info' then
    ParseAndTriggerSymbolInfo(Line)
  else if MsgType = 'order_result' then
  begin
    Ok := ExtractJsonBool(Line, 'success');
    Ticket := ExtractJsonInt64(Line, 'ticket');
    Info := ExtractJsonString(Line, 'message');
    if Assigned(FOnOrderResult) then
      FOnOrderResult(Self, Ok, Ticket, Info);
  end
  else if MsgType = 'log' then
  begin
    DoLog('[MT] ' + ExtractJsonString(Line, 'message'));
  end;
end;

function TMetaTrader4DClient.SendMarketOrder(const Symbol: string; Side: TTradeSide;
  Volume, StopLoss, TakeProfit: Double; const Comment: string): Boolean;
var
  SideStr: string;
begin
  if Side = tsBuy then SideStr := 'BUY' else SideStr := 'SELL';
  Result := SendRawLine(Format(
    '{"cmd":"order","symbol":"%s","side":"%s","volume":%s,"sl":%s,"tp":%s,"magic":%d,"comment":"%s"}',
    [EscapeJson(Symbol), SideStr, FloatToJson(Volume), FloatToJson(StopLoss),
     FloatToJson(TakeProfit), FMagicNumber, EscapeJson(Comment)]));
end;

function TMetaTrader4DClient.ModifyPosition(Ticket: Int64; StopLoss, TakeProfit: Double): Boolean;
begin
  Result := SendRawLine(Format('{"cmd":"modify","ticket":%d,"sl":%s,"tp":%s}',
    [Ticket, FloatToJson(StopLoss), FloatToJson(TakeProfit)]));
end;

function TMetaTrader4DClient.ClosePosition(Ticket: Int64; const Symbol: string; Volume: Double): Boolean;
begin
  Result := SendRawLine(Format('{"cmd":"close","ticket":%d,"symbol":"%s","volume":%s}',
    [Ticket, EscapeJson(Symbol), FloatToJson(Volume)]));
end;

function TMetaTrader4DClient.RequestPrice(const Symbol: string): Boolean;
begin
  Result := SendRawLine(Format('{"cmd":"price","symbol":"%s"}', [EscapeJson(Symbol)]));
end;

function TMetaTrader4DClient.RequestCandles(const Symbol, Timeframe: string; Count: Integer): Boolean;
begin
  Result := SendRawLine(Format('{"cmd":"candles","symbol":"%s","tf":"%s","count":%d}',
    [EscapeJson(Symbol), EscapeJson(Timeframe), Count]));
end;

function TMetaTrader4DClient.RequestAccountInfo: Boolean;
begin
  Result := SendRawLine('{"cmd":"account"}');
end;

function TMetaTrader4DClient.RequestPositions: Boolean;
begin
  Result := SendRawLine('{"cmd":"positions"}');
end;

function TMetaTrader4DClient.RequestSymbolInfo(const Symbol: string): Boolean;
begin
  Result := SendRawLine(Format('{"cmd":"symbol_info","symbol":"%s"}', [EscapeJson(Symbol)]));
end;

initialization
  {$IFDEF FPC}
  JsonFmt := DefaultFormatSettings;
  {$ELSE}
  JsonFmt := FormatSettings;
  {$ENDIF}
  JsonFmt.DecimalSeparator := '.';

end.
