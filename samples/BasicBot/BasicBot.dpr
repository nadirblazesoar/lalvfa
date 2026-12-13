{==============================================================================}
{                                                                              }
{  MetaTrader4D - MetaTrader AutoTrade Library for Delphi & Free Pascal       }
{                                                                              }
{  Created by: Shaahin Ashayeri with AI assistance                             }
{  GitHub: https://github.com/DelphiMan68/MetaTrader4D                        }
{  License: MIT License                                                        }
{                                                                              }
{==============================================================================}
program BasicBot;

{$APPTYPE CONSOLE}

{$IFDEF FPC}
  {$MODE delphi}{$H+}
{$ENDIF}

uses
  SysUtils,
  MetaTrader4D in '..\..\src\MetaTrader4D.pas';

type
  TTradingBot = class
  private
    FOrderSent: Boolean;
  public
    procedure OnLog(Sender: TObject; const Msg: string);
    procedure OnTick(Sender: TObject; const Symbol: string; Bid, Ask: Double);
    procedure OnAccountInfo(Sender: TObject; const Info: TAccountInfoData);
    procedure OnPositions(Sender: TObject; const Positions: TPositionArray);
    procedure OnOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string);
  end;

procedure TTradingBot.OnLog(Sender: TObject; const Msg: string);
begin
  WriteLn('[LOG] ', Msg);
end;

procedure TTradingBot.OnTick(Sender: TObject; const Symbol: string; Bid, Ask: Double);
var
  Client: TMetaTrader4DClient;
begin
  WriteLn(Format('Tick received: %s | Bid: %.5f | Ask: %.5f', [Symbol, Bid, Ask]));
  
  if not FOrderSent then
  begin
    FOrderSent := True;
    Client := TMetaTrader4DClient(Sender);
    Client.SendMarketOrder(Symbol, tsBuy, 0.01, 0, 0, 'MetaTrader4D Bot');
  end;
end;

procedure TTradingBot.OnAccountInfo(Sender: TObject; const Info: TAccountInfoData);
begin
  WriteLn(Format('[ACCOUNT] Balance: %.2f | Equity: %.2f | Free Margin: %.2f',
    [Info.Balance, Info.Equity, Info.MarginFree]));
end;

procedure TTradingBot.OnPositions(Sender: TObject; const Positions: TPositionArray);
begin
  WriteLn(Format('[POSITIONS] Active open positions: %d', [Length(Positions)]));
end;

procedure TTradingBot.OnOrderResult(Sender: TObject; Success: Boolean; Ticket: Int64; const Info: string);
begin
  if Success then
    WriteLn(Format('Order execution success! Ticket ID: %d | Message: %s', [Ticket, Info]))
  else
    WriteLn(Format('Order execution failed! Error: %s', [Info]));
end;

var
  Client: TMetaTrader4DClient;
  Bot: TTradingBot;
  I: Integer;
begin
  Bot := TTradingBot.Create;
  Client := TMetaTrader4DClient.Create('127.0.0.1', 9090);
  try
    Client.OnLog := Bot.OnLog;
    Client.OnTick := Bot.OnTick;
    Client.OnAccountInfo := Bot.OnAccountInfo;
    Client.OnPositions := Bot.OnPositions;
    Client.OnOrderResult := Bot.OnOrderResult;

    if Client.Listen then
    begin
      WriteLn('Attach the MetaTrader4D_Bridge EA to a chart in MT5 (waiting 60 s)...');
      if Client.WaitForClient(60000) then
      begin
        Client.RequestAccountInfo;
        Client.RequestPositions;
        Client.RequestPrice('EURUSD');
        // Poll() already waits up to 50 ms for data, so no Sleep is needed
        for I := 1 to 200 do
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
