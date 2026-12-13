//+------------------------------------------------------------------+
//|                                        MetaTrader4D_Bridge.mq5   |
//|                    Created by Shaahin Ashayeri with AI assistance|
//|                    https://github.com/DelphiMan68/MetaTrader4D   |
//+------------------------------------------------------------------+
// MQL5 can only open TCP connections (it cannot listen), so this EA is the
// TCP CLIENT. The Delphi / Free Pascal program (MetaTrader4D) is the SERVER:
// start it first (Client.Listen), then attach this EA to a chart.
//
// REQUIRED in MT5:  Tools > Options > Expert Advisors
//   - enable "Allow algorithmic trading"
//   - add the server address (e.g. 127.0.0.1) to the allowed addresses list,
//     otherwise SocketConnect() fails with error 4014.
#property copyright "Shaahin Ashayeri with AI assistance - https://github.com/DelphiMan68/MetaTrader4D"
#property link      "https://github.com/DelphiMan68/MetaTrader4D"
#property version   "1.30"

#include <Trade\Trade.mqh>

input string InpServerHost  = "127.0.0.1"; // Address of the Delphi/FPC program
input ushort InpServerPort  = 9090;        // Port of the Delphi/FPC program
input string InpWatchSymbol = "EURUSD";    // Symbol pushed on every tick ("" = chart symbol)
input int    InpDeviation   = 20;          // Max slippage in points for market orders

CTrade trade;
int    sock = INVALID_HANDLE;
string recv_buffer = "";
uint   last_connect_try = 0;

//--- helpers -------------------------------------------------------
string WatchSymbol()
{
   return (InpWatchSymbol != "") ? InpWatchSymbol : _Symbol;
}

ENUM_TIMEFRAMES ParseTimeframe(const string tf)
{
   if(tf == "M1")  return PERIOD_M1;
   if(tf == "M5")  return PERIOD_M5;
   if(tf == "M15") return PERIOD_M15;
   if(tf == "M30") return PERIOD_M30;
   if(tf == "H1")  return PERIOD_H1;
   if(tf == "H4")  return PERIOD_H4;
   if(tf == "D1")  return PERIOD_D1;
   if(tf == "W1")  return PERIOD_W1;
   if(tf == "MN1") return PERIOD_MN1;
   return PERIOD_H1;
}

string JsonEscape(const string s)
{
   string r = s;
   StringReplace(r, "\\", "\\\\");
   StringReplace(r, "\"", "\\\"");
   StringReplace(r, "\r", "\\r");
   StringReplace(r, "\n", "\\n");
   StringReplace(r, "\t", "\\t");
   return r;
}

string ExtractJsonStr(const string json, const string key)
{
   string pat = "\"" + key + "\"";
   int p = StringFind(json, pat);
   if(p < 0) return "";
   int colon = StringFind(json, ":", p + StringLen(pat));
   if(colon < 0) return "";
   int q1 = StringFind(json, "\"", colon + 1);
   if(q1 < 0) return "";
   int q2 = StringFind(json, "\"", q1 + 1);
   if(q2 < 0) return "";
   return StringSubstr(json, q1 + 1, q2 - q1 - 1);
}

double ExtractJsonNum(const string json, const string key)
{
   string pat = "\"" + key + "\"";
   int p = StringFind(json, pat);
   if(p < 0) return 0.0;
   int colon = StringFind(json, ":", p + StringLen(pat));
   if(colon < 0) return 0.0;
   string sub = StringSubstr(json, colon + 1, 32);
   StringTrimLeft(sub);
   return StringToDouble(sub);
}

long ExtractJsonLong(const string json, const string key)
{
   return (long)ExtractJsonNum(json, key);
}

//--- sending -------------------------------------------------------
bool SendLine(const string line)
{
   if(sock == INVALID_HANDLE || !SocketIsConnected(sock)) return false;

   string msg = line + "\n";
   uchar data[];
   int len = StringToCharArray(msg, data, 0, WHOLE_ARRAY, CP_UTF8);
   if(len <= 1) return false;
   ArrayResize(data, len - 1);          // drop the terminating zero
   int total = len - 1;

   while(total > 0)
   {
      int sent = SocketSend(sock, data, total);
      if(sent <= 0) return false;
      if(sent >= total) break;
      uchar rest[];
      ArrayCopy(rest, data, 0, sent, total - sent);
      ArrayResize(data, total - sent);
      ArrayCopy(data, rest, 0, 0, total - sent);
      total -= sent;
   }
   return true;
}

void SendLog(const string text)
{
   SendLine("{\"type\":\"log\",\"message\":\"" + JsonEscape(text) + "\"}");
}

void SendTick(const string sym)
{
   MqlTick tick;
   if(SymbolInfoTick(sym, tick))
   {
      string j = StringFormat("{\"type\":\"tick\",\"symbol\":\"%s\",\"bid\":%.8f,\"ask\":%.8f}",
                              JsonEscape(sym), tick.bid, tick.ask);
      SendLine(j);
   }
}

void SendCandles(const string sym, const string tfStr, int count)
{
   if(count <= 0) count = 10;
   if(count > 500) count = 500;

   ENUM_TIMEFRAMES tf = ParseTimeframe(tfStr);
   MqlRates rates[];
   ArraySetAsSeries(rates, false);      // oldest candle first

   // start position 1 = last CLOSED candle (the forming candle is skipped)
   int copied = CopyRates(sym, tf, 1, count, rates);
   if(copied <= 0)
   {
      SendLog("Failed to copy candle rates for " + sym);
      return;
   }

   string json = "{\"type\":\"candles\",\"symbol\":\"" + JsonEscape(sym) +
                 "\",\"tf\":\"" + JsonEscape(tfStr) + "\",\"data\":[";
   for(int i = 0; i < copied; i++)
   {
      if(i > 0) json += ",";
      json += StringFormat(
         "{\"time\":%I64d,\"open\":%.8f,\"high\":%.8f,\"low\":%.8f,\"close\":%.8f,\"volume\":%I64u}",
         (long)rates[i].time,
         rates[i].open,
         rates[i].high,
         rates[i].low,
         rates[i].close,
         rates[i].tick_volume
      );
   }
   json += "]}";
   SendLine(json);
}

void SendAccountInfo()
{
   string json = StringFormat(
      "{\"type\":\"account_info\",\"login\":%I64d,\"balance\":%.2f,\"equity\":%.2f,\"margin\":%.2f,\"margin_free\":%.2f,\"margin_level\":%.2f,\"leverage\":%d,\"currency\":\"%s\"}",
      AccountInfoInteger(ACCOUNT_LOGIN),
      AccountInfoDouble(ACCOUNT_BALANCE),
      AccountInfoDouble(ACCOUNT_EQUITY),
      AccountInfoDouble(ACCOUNT_MARGIN),
      AccountInfoDouble(ACCOUNT_MARGIN_FREE),
      AccountInfoDouble(ACCOUNT_MARGIN_LEVEL),
      (int)AccountInfoInteger(ACCOUNT_LEVERAGE),
      JsonEscape(AccountInfoString(ACCOUNT_CURRENCY))
   );
   SendLine(json);
}

void SendPositions()
{
   int total = PositionsTotal();
   string json = "{\"type\":\"positions\",\"data\":[";
   int count = 0;

   for(int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && PositionSelectByTicket(ticket))
      {
         if(count > 0) json += ",";
         string ptype = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? "BUY" : "SELL";
         json += StringFormat(
            "{\"ticket\":%I64u,\"symbol\":\"%s\",\"type\":\"%s\",\"volume\":%.2f,\"price_open\":%.8f,\"price_current\":%.8f,\"sl\":%.8f,\"tp\":%.8f,\"profit\":%.2f,\"swap\":%.2f,\"magic\":%I64d,\"comment\":\"%s\"}",
            ticket,
            JsonEscape(PositionGetString(POSITION_SYMBOL)),
            ptype,
            PositionGetDouble(POSITION_VOLUME),
            PositionGetDouble(POSITION_PRICE_OPEN),
            PositionGetDouble(POSITION_PRICE_CURRENT),
            PositionGetDouble(POSITION_SL),
            PositionGetDouble(POSITION_TP),
            PositionGetDouble(POSITION_PROFIT),
            PositionGetDouble(POSITION_SWAP),
            PositionGetInteger(POSITION_MAGIC),
            JsonEscape(PositionGetString(POSITION_COMMENT))
         );
         count++;
      }
   }
   json += "]}";
   SendLine(json);
}

void SendSymbolInfo(const string sym)
{
   string symbol = (sym != "") ? sym : WatchSymbol();
   SymbolSelect(symbol, true);
   string json = StringFormat(
      "{\"type\":\"symbol_info\",\"symbol\":\"%s\",\"digits\":%d,\"spread\":%d,\"point\":%.8f,\"tick_size\":%.8f,\"tick_value\":%.8f,\"vol_min\":%.2f,\"vol_max\":%.2f,\"vol_step\":%.2f}",
      JsonEscape(symbol),
      (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS),
      (int)SymbolInfoInteger(symbol, SYMBOL_SPREAD),
      SymbolInfoDouble(symbol, SYMBOL_POINT),
      SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE),
      SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE),
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN),
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX),
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP)
   );
   SendLine(json);
}

void SendOrderResult(const bool ok, const ulong ticket, const string message)
{
   string resp = StringFormat("{\"type\":\"order_result\",\"success\":%s,\"ticket\":%I64u,\"message\":\"%s\"}",
                              (ok ? "true" : "false"), ticket, JsonEscape(message));
   SendLine(resp);
}

//--- commands coming from Delphi / Free Pascal ----------------------
void HandleCommand(const string cmdLine)
{
   string cmd = ExtractJsonStr(cmdLine, "cmd");

   if(cmd == "price")
   {
      string sym = ExtractJsonStr(cmdLine, "symbol");
      if(sym == "") sym = WatchSymbol();
      SymbolSelect(sym, true);
      SendTick(sym);
   }
   else if(cmd == "candles")
   {
      string sym = ExtractJsonStr(cmdLine, "symbol");
      if(sym == "") sym = WatchSymbol();
      SymbolSelect(sym, true);
      string tf = ExtractJsonStr(cmdLine, "tf");
      if(tf == "") tf = "H1";
      int count = (int)ExtractJsonLong(cmdLine, "count");
      SendCandles(sym, tf, count);
   }
   else if(cmd == "account")
   {
      SendAccountInfo();
   }
   else if(cmd == "positions")
   {
      SendPositions();
   }
   else if(cmd == "symbol_info")
   {
      SendSymbolInfo(ExtractJsonStr(cmdLine, "symbol"));
   }
   else if(cmd == "order")
   {
      string sym     = ExtractJsonStr(cmdLine, "symbol");
      string side    = ExtractJsonStr(cmdLine, "side");
      double vol     = ExtractJsonNum(cmdLine, "volume");
      double sl      = ExtractJsonNum(cmdLine, "sl");
      double tp      = ExtractJsonNum(cmdLine, "tp");
      long   magic   = ExtractJsonLong(cmdLine, "magic");
      string comment = ExtractJsonStr(cmdLine, "comment");

      SymbolSelect(sym, true);
      trade.SetExpertMagicNumber((ulong)magic);
      trade.SetDeviationInPoints(InpDeviation);
      trade.SetTypeFillingBySymbol(sym);

      bool ok = false;
      if(side == "BUY")
         ok = trade.Buy(vol, sym, 0.0, sl, tp, comment);
      else if(side == "SELL")
         ok = trade.Sell(vol, sym, 0.0, sl, tp, comment);
      else
      {
         SendOrderResult(false, 0, "Unknown side: " + side);
         return;
      }

      // the order ticket equals the position ticket on hedging accounts
      ulong order  = trade.ResultOrder();
      ulong deal   = trade.ResultDeal();
      ulong ticket = (order > 0 ? order : deal);
      SendOrderResult(ok, ticket, trade.ResultRetcodeDescription());
   }
   else if(cmd == "modify")
   {
      ulong  ticket = (ulong)ExtractJsonLong(cmdLine, "ticket");
      double sl = ExtractJsonNum(cmdLine, "sl");
      double tp = ExtractJsonNum(cmdLine, "tp");
      bool ok = trade.PositionModify(ticket, sl, tp);
      SendOrderResult(ok, ticket, trade.ResultRetcodeDescription());
   }
   else if(cmd == "close")
   {
      ulong  ticket = (ulong)ExtractJsonLong(cmdLine, "ticket");
      double vol = ExtractJsonNum(cmdLine, "volume");
      bool ok;
      if(vol > 0.0)
         ok = trade.PositionClosePartial(ticket, vol, InpDeviation);
      else
         ok = trade.PositionClose(ticket, InpDeviation);
      SendOrderResult(ok, ticket, trade.ResultRetcodeDescription());
   }
   else if(cmd != "")
   {
      SendLog("Unknown command: " + cmd);
   }
}

//--- connection management ------------------------------------------
void EnsureConnected()
{
   if(sock != INVALID_HANDLE && SocketIsConnected(sock))
      return;

   if(sock != INVALID_HANDLE)
   {
      SocketClose(sock);
      sock = INVALID_HANDLE;
      recv_buffer = "";
   }

   // do not hammer the server: one attempt every 2 seconds
   uint now = GetTickCount();
   if(last_connect_try != 0 && (now - last_connect_try) < 2000)
      return;
   last_connect_try = now;

   sock = SocketCreate();
   if(sock == INVALID_HANDLE)
   {
      Print("MetaTrader4D: SocketCreate failed, error ", GetLastError());
      return;
   }

   if(!SocketConnect(sock, InpServerHost, InpServerPort, 1000))
   {
      Print("MetaTrader4D: cannot connect to ", InpServerHost, ":", InpServerPort,
            " (error ", GetLastError(), "). Is the Delphi program listening, and is the address",
            " in Tools > Options > Expert Advisors > allowed addresses?");
      SocketClose(sock);
      sock = INVALID_HANDLE;
      return;
   }

   Print("MetaTrader4D: connected to ", InpServerHost, ":", InpServerPort);
   SendLog("MetaTrader4D Bridge Connected");
   SendTick(WatchSymbol());
}

int OnInit()
{
   EventSetMillisecondTimer(100);
   EnsureConnected();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(sock != INVALID_HANDLE)
   {
      SocketClose(sock);
      sock = INVALID_HANDLE;
   }
}

void OnTick()
{
   if(sock == INVALID_HANDLE) return;
   if(Symbol() == WatchSymbol())
      SendTick(WatchSymbol());
}

void OnTimer()
{
   EnsureConnected();
   if(sock == INVALID_HANDLE || !SocketIsConnected(sock)) return;

   uint readable = SocketIsReadable(sock);
   if(readable > 0)
   {
      uchar buf[];
      int readBytes = SocketRead(sock, buf, readable, 100);
      if(readBytes > 0)
      {
         recv_buffer += CharArrayToString(buf, 0, readBytes, CP_UTF8);
         int nl;
         while((nl = StringFind(recv_buffer, "\n")) >= 0)
         {
            string oneLine = StringSubstr(recv_buffer, 0, nl);
            recv_buffer = StringSubstr(recv_buffer, nl + 1);
            StringTrimRight(oneLine);
            if(StringLen(oneLine) > 0)
               HandleCommand(oneLine);
         }
      }
      else if(readBytes < 0)
      {
         SocketClose(sock);
         sock = INVALID_HANDLE;
         recv_buffer = "";
      }
   }
}
