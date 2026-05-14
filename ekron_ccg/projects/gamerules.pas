unit GameRules;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, DateUtils, Generics.Collections,
  CardEngine; // <- your existing engine unit

type
  // A single card reference (we store pointer to TCard)
  PMoveCard = ^TMoveCard;
  TMoveCard = record
    Card: TCard;
    FaceUpBefore: Boolean; // whether it was face-up before move
  end;

  // A move: from which pile index to which pile index, and the list of cards moved.
  // We store pile indexes (or pointers) depending on how your engine identifies piles.
  TMove = record
    FromPileName: string; // use pile.Name
    ToPileName: string;
    Cards: array of TCard; // moved cards in order (bottom -> top)
    FlipBack: Boolean;     // whether we flipped a card in the source pile after the move (Klondike)
    TimeStamp: TDateTime;
  end;

  TMoveList = specialize TObjectList<TObject>;

  { TUndoManager }
  TUndoManager = class
  private
    FStack: array of TMove;
    FMaxDepth: Integer;
  public
    constructor Create(MaxDepth: Integer = 100);
    procedure Push(const M: TMove);
    function Pop(out M: TMove): Boolean;
    procedure Clear;
    function CanUndo: Boolean;
    property MaxDepth: Integer read FMaxDepth write FMaxDepth;
  end;

  { TScoring - simple scoring implementation (Klondike standard) }
  TScoring = class
  private
    FScore: Integer;
    FStartTime: TDateTime;
    FLastMoveTime: TDateTime;
  public
    constructor Create;
    procedure Reset;
    procedure OnDealToTable;    // e.g., -5
    procedure OnMoveToFoundation; // +10
    procedure OnMoveToTable;    // -5 (if moving from foundation back to table)
    procedure OnUndo;          // reverse score effects as needed (simple: -10)
    function GetScore: Integer;
    function GetElapsedSeconds: Integer;
  end;

  { TGameRules - orchestrates undo, scoring, win detection, auto-complete }
  TGameRules = class
  private
    FEngine: TCardGameEngine;
    FUndo: TUndoManager;
    FScore: TScoring;
  public
    constructor Create(AEngine: TCardGameEngine; AUndoDepth: Integer = 200);
    destructor Destroy; override;

    // Called by UI after performing a move (so the rules manager records it)
    procedure RecordMove(const FromName, ToName: string; MovedCards: array of TCard; FlippedSourceCard: Boolean);

    // Try undo last move; returns true if undone
    function Undo: Boolean;

    // Check for a win (e.g., all foundations have 13 cards)
    function CheckWin: Boolean;

    // Auto-complete: move everything possible to foundations.
    // Returns number of moves performed.
    function AutoComplete: Integer;

    property UndoManager: TUndoManager read FUndo;
    property Scoring: TScoring read FScore;
  end;

implementation

{ TUndoManager }

constructor TUndoManager.Create(MaxDepth: Integer = 100);
begin
  inherited Create;
  FMaxDepth := MaxDepth;
  SetLength(FStack, 0);
end;

procedure TUndoManager.Push(const M: TMove);
begin
  // push with max depth
  if Length(FStack) >= FMaxDepth then
  begin
    // drop bottom element (simple FIFO trim)
    Delete(FStack, 0, 1);
  end;
  SetLength(FStack, Length(FStack) + 1);
  FStack[High(FStack)] := M;
end;

function TUndoManager.Pop(out M: TMove): Boolean;
begin
  if Length(FStack) = 0 then
  begin
    Result := False;
    Exit;
  end;
  M := FStack[High(FStack)];
  SetLength(FStack, Length(FStack) - 1);
  Result := True;
end;

procedure TUndoManager.Clear;
begin
  SetLength(FStack, 0);
end;

function TUndoManager.CanUndo: Boolean;
begin
  Result := Length(FStack) > 0;
end;

{ TScoring }

constructor TScoring.Create;
begin
  inherited Create;
  Reset;
end;

procedure TScoring.Reset;
begin
  FScore := 0;
  FStartTime := Now;
  FLastMoveTime := Now;
end;

procedure TScoring.OnDealToTable;
begin
  // typical Klondike dealing from stock to table: -5
  FScore := FScore - 5;
  FLastMoveTime := Now;
end;

procedure TScoring.OnMoveToFoundation;
begin
  FScore := FScore + 10;
  FLastMoveTime := Now;
end;

procedure TScoring.OnMoveToTable;
begin
  // moving from foundation back to table can deduct points in some variants
  FScore := FScore - 15;
  FLastMoveTime := Now;
end;

procedure TScoring.OnUndo;
begin
  // conservative: subtract small amount or reverse last scoring (simple approach)
  FScore := FScore - 10;
  FLastMoveTime := Now;
end;

function TScoring.GetScore: Integer;
begin
  Result := FScore;
end;

function TScoring.GetElapsedSeconds: Integer;
begin
  Result := SecondsBetween(Now, FStartTime);
end;

{ TGameRules }

constructor TGameRules.Create(AEngine: TCardGameEngine; AUndoDepth: Integer = 200);
begin
  inherited Create;
  FEngine := AEngine;
  FUndo := TUndoManager.Create(AUndoDepth);
  FScore := TScoring.Create;
end;

destructor TGameRules.Destroy;
begin
  FUndo.Free;
  FScore.Free;
  inherited Destroy;
end;

// Helper: clone dynamic array of TCard into the move record (we only store pointers)
procedure CloneCardsIntoMove(var Dest: TMove; const FromName: string; const ToName: string; Moved: array of TCard; Flipped: Boolean);
var
  i: Integer;
begin
  Dest.FromPileName := FromName;
  Dest.ToPileName := ToName;
  Dest.FlipBack := Flipped;
  Dest.TimeStamp := Now;
  SetLength(Dest.Cards, Length(Moved));
  for i := 0 to High(Moved) do
    Dest.Cards[i] := Moved[i];
end;

procedure TGameRules.RecordMove(const FromName, ToName: string; MovedCards: array of TCard; FlippedSourceCard: Boolean);
var
  mv: TMove;
begin
  FillChar(mv, SizeOf(mv), 0);
  CloneCardsIntoMove(mv, FromName, ToName, MovedCards, FlippedSourceCard);
  FUndo.Push(mv);

  // Score bookkeeping: if moving to foundation, increase
  // Try to infer whether destination is a foundation by name containing "foundation" or "found"
  if Pos('found', LowerCase(ToName)) > 0 then
    FScore.OnMoveToFoundation
  else
    ; // other moves handled elsewhere
end;

function TGameRules.Undo: Boolean;
var
  mv: TMove;
  fromPile, toPile: TCardPile;
  i: Integer;
  card: TCard;
begin
  Result := False;
  if not FUndo.Pop(mv) then Exit;

  // find piles by name
  fromPile := FEngine.GetPile(mv.FromPileName);
  toPile := FEngine.GetPile(mv.ToPileName);

  if (fromPile = nil) or (toPile = nil) then
    Exit;

  // move cards back in reverse order
  for i := High(mv.Cards) downto 0 do
  begin
    card := mv.Cards[i];
    // remove from ToPile (should be the top)
    // Use RemoveCard method from TCardPile
    toPile.RemoveCard;
    fromPile.AddCard(card);
    // restore face-up state (we stored the prior state in record if needed)
    // We didn't store FaceUpBefore per card in this simple model – if you need that, expand TMove to hold boolean per card
    card.FaceUp := True; // default; adapt if you store previous face state
  end;

  // if the original source card was flipped after move, flip it back
  if mv.FlipBack then
  begin
    // assume fromPile.TopCard exists
    if fromPile.Count > 0 then
      fromPile.TopCard.FaceUp := True; // or False depending on original rules – adapt as needed
  end;

  // scoring reverse / undo hook
  FScore.OnUndo;

  Result := True;
end;

function TGameRules.CheckWin: Boolean;
var
  pile: TCardPile;
  i: Integer;
begin
  // Simple rule: every pile whose name contains 'found' or 'foundation' must have 13 cards
  Result := True;
  for i := 0 to FEngine.Piles.Count - 1 do
  begin
    pile := TCardPile(FEngine.Piles[i]);
    if (Pos('found', LowerCase(pile.Name)) > 0) or (Pos('foundation', LowerCase(pile.Name)) > 0) then
    begin
      if pile.Count <> 13 then
      begin
        Result := False;
        Exit;
      end;
    end;
  end;
end;

function TGameRules.AutoComplete: Integer;
var
  changed: Boolean;
  movedTotal: Integer;
  sourcePile, destPile: TCardPile;
  card: TCard;
  i: Integer;

  // helper to find target foundation for a given card
  function FindFoundationForCard(c: TCard): TCardPile;
  var
    p: TCardPile;
    j: Integer;
  begin
    Result := nil;
    for j := 0 to FEngine.Piles.Count - 1 do
    begin
      p := TCardPile(FEngine.Piles[j]);
      if (Pos('found', LowerCase(p.Name)) > 0) or (Pos('foundation', LowerCase(p.Name)) > 0) then
      begin
        // If empty foundation, only Ace fits
        if p.Count = 0 then
        begin
          if c.Rank = rAce then
          begin
            Result := p;
            Exit;
          end;
        end
        else
        begin
          // top card on foundation
          if Assigned(p.TopCard) then
          begin
            // suit must match and rank must be previous (e.g., base rank +1)
            if p.TopCard.Suit = c.Suit then
            begin
              if Ord(c.Rank) = Ord(p.TopCard.Rank) + 1 then
              begin
                Result := p;
                Exit;
              end;
            end;
          end;
        end;
      end;
    end;
  end;

begin
  movedTotal := 0;
  repeat
    changed := False;
    // scan all piles (table, waste, etc.) for face-up cards that can move to foundation
    for i := 0 to FEngine.Piles.Count - 1 do
    begin
      sourcePile := TCardPile(FEngine.Piles[i]);

      // skip foundation piles as source only if moving back is allowed, we don't want that in auto-complete
      if (Pos('found', LowerCase(sourcePile.Name)) > 0) then
        Continue;

      // only consider top-most face-up card(s)
      if sourcePile.Count = 0 then Continue;
      card := sourcePile.TopCard;
      if not Assigned(card) then Continue;
      if not card.FaceUp then Continue;

      // find candidate foundation
      destPile := FindFoundationForCard(card);
      if Assigned(destPile) then
      begin
        // perform the move within engine API
        // Use RemoveCard method from TCardPile
        sourcePile.RemoveCard;
        destPile.AddCard(card);
        card.FaceUp := True;
        // record move in undo stack
        RecordMove(sourcePile.Name, destPile.Name, [card], False);
        // update scoring
        FScore.OnMoveToFoundation;
        Inc(movedTotal);
        changed := True;
        // break out to restart scanning from beginning (greedy)
        Break;
      end;
    end;
  until not changed;

  Result := movedTotal;
end;

end.
