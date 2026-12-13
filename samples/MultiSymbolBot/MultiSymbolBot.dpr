{==============================================================================}
{                                                                              }
{  MetaTrader4D - MetaTrader AutoTrade Library for Delphi & Free Pascal       }
{                                                                              }
{  Created by: Shaahin Ashayeri with AI assistance                             }
{  GitHub: https://github.com/DelphiMan68/MetaTrader4D                        }
{  License: MIT License                                                        }
{                                                                              }
{==============================================================================}
program MultiSymbolBot;

{$APPTYPE CONSOLE}

{$IFDEF FPC}
  {$MODE delphi}{$H+}
{$ENDIF}

uses
  SysUtils,
  MetaTrader4D in '..\..\src\MetaTrader4D.pas';

type
  TMultiBot = class
  public
    procedure OnLog(Sender: TObject; const Msg: string);
    procedure OnTick(Sender: TObject; const Symbol: string; Bid, Ask: Double);
    procedure OnSymbolInfo(Sender: TObject; const Info: TSymbolInfoData);
    procedure OnOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string);
  end;

procedure TMultiBot.OnLog(Sender: TObject; const Msg: string);
begin
  WriteLn('[MULTI-LOG] ', Msg);
end;

procedure TMultiBot.OnTick(Sender: TObject; const Symbol: string; Bid, Ask: Double);
begin
  WriteLn(Format('[MULTI-TICK] %s -> Bid: %.5f, Ask: %.5f', [Symbol, Bid, Ask]));
end;

procedure TMultiBot.OnSymbolInfo(Sender: TObject; const Info: TSymbolInfoData);
begin
  WriteLn(Format('[SYMBOL-SPECS] %s -> Digits: %d, Spread: %d, MinLot: %.2f',
    [Info.Symbol, Info.Digits, Info.Spread, Info.VolumeMin]));
end;

procedure TMultiBot.OnOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string);
begin
  WriteLn(Format('[MULTI-ORDER] Success: %s | Ticket: %d | Info: %s', [BoolToStr(Success, True), Ticket, Info]));
end;

var
  Client: TMetaTrader4DClient;
  Bot: TMultiBot;
  I: Integer;
begin
  Bot := TMultiBot.Create;
  Client := TMetaTrader4DClient.Create('127.0.0.1', 9090);
  try
    Client.OnLog := Bot.OnLog;
    Client.OnTick := Bot.OnTick;
    Client.OnSymbolInfo := Bot.OnSymbolInfo;
    Client.OnOrderResult := Bot.OnOrderResult;

    if Client.Listen then
    begin
      WriteLn('Attach the MetaTrader4D_Bridge EA to a chart in MT5 (waiting 60 s)...');
      if Client.WaitForClient(60000) then
      begin
        Client.RequestSymbolInfo('EURUSD');
        Client.RequestSymbolInfo('GBPUSD');
        for I := 1 to 100 do
          Client.Poll(50);
      end
      else
        WriteLn('The EA did not connect. See the setup notes in README.md.');
      Client.Disconnect;
    end;
  finally
    Client.Free;
    Bot.Free;
  end;
end.
