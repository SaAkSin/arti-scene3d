{ The row of tabs for the models that TSketchDocuments has open. }
unit Scene3D.Sketch.DocumentTabs;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Graphics, Vcl.Controls,
  Scene3D.Sketch.Documents;

type
  { What is at a place }
  TDocumentTabPart = (tpNone, tpTab, tpClose, tpNew);
  TDocumentEvent = procedure(Sender: TObject; Index: Integer) of object;

  { A click shows a model, the mouse pulls a tab to another place, and the wheel moves the row
    when it is too long. A dot stands for changes that are not saved. The program calls Follow
    whenever one of the models could have changed, which includes OnChange of Documents. }
  TSketchDocumentTabs = class(TCustomControl)
  private
    FDocuments: TSketchDocuments;
    FTitles: TArray<string>;
    FDots: TArray<Boolean>;
    FShown: Integer;
    FHot, FPressed: TDocumentTabPart;
    FHotIndex, FPressedIndex: Integer;
    FLeft: Integer;
    FOnClose: TDocumentEvent;
    FOnNew: TNotifyEvent;
    procedure Point(X, Y: Integer);
    procedure SetDocuments(Value: TSketchDocuments);
    procedure SetLeftmost(Value: Integer);
    function WidthOf(Index: Integer): Integer;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    { Looks for what is different in Documents }
    procedure Follow;
    { From 0. Behind the last one is the button for a new model. }
    function TabRect(Index: Integer): TRect;
    { Where one closes it }
    function CloseRect(Index: Integer): TRect;
    function PartAt(X, Y: Integer; out Index: Integer): TDocumentTabPart;
  published
    property Documents: TSketchDocuments read FDocuments write SetDocuments;
    property Align;
    property Color default TColor($00EBE5E1);
    property Font;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    { The user wants to close a model. The program asks whether to save it, and then calls
      Close of Documents. Without this it is closed at once. }
    property OnClose: TDocumentEvent read FOnClose write FOnClose;
    { The user wants a new model. Without this Add of Documents is called. }
    property OnNew: TNotifyEvent read FOnNew write FOnNew;
  end;

implementation

const
  Room = 12;
  CloseSize = 16;
  NewWidth = 32;
  Narrowest = 90;
  Widest = 220;
  Ink = TColor($00463A33);
  Pale = TColor($00857A73);
  Line = TColor($00CFC7C1);
  Under = TColor($00DBD3CE);

constructor TSketchDocumentTabs.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Color := TColor($00EBE5E1);
  Width := 400;
  Height := 28;
  FHotIndex := -1;
  FPressedIndex := -1;
end;

procedure TSketchDocumentTabs.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation <> opRemove) or (AComponent <> FDocuments) then Exit;
  FDocuments := nil;
  Follow;
end;

procedure TSketchDocumentTabs.SetDocuments(Value: TSketchDocuments);
begin
  if Value = FDocuments then Exit;
  if FDocuments <> nil then FDocuments.RemoveFreeNotification(Self);
  FDocuments := Value;
  if FDocuments <> nil then FDocuments.FreeNotification(Self);
  Follow;
end;

procedure TSketchDocumentTabs.Follow;
var
  Titles: TArray<string>;
  Dots: TArray<Boolean>;
  I, Shown: Integer;
  Same: Boolean;
  R: TRect;
begin
  Titles := nil;
  Dots := nil;
  Shown := -1;
  if FDocuments <> nil then
  begin
    SetLength(Titles, FDocuments.Count);
    SetLength(Dots, FDocuments.Count);
    for I := 0 to High(Titles) do
    begin
      Titles[I] := FDocuments[I].Title;
      Dots[I] := FDocuments[I].HasChanges;
    end;
    Shown := FDocuments.Index;
  end;
  Same := (Length(Titles) = Length(FTitles)) and (Shown = FShown);
  for I := 0 to High(Titles) do
    Same := Same and (Titles[I] = FTitles[I]) and (Dots[I] = FDots[I]);
  if Same then Exit;
  FTitles := Titles;
  FDots := Dots;
  FShown := Shown;
  FHot := tpNone;
  FHotIndex := -1;
  { The one that is shown can be seen. }
  SetLeftmost(FLeft);
  if Shown >= 0 then
  begin
    R := TabRect(Shown);
    if R.Right > Width then SetLeftmost(FLeft + R.Right - Width);
    R := TabRect(Shown);
    if R.Left < 0 then SetLeftmost(FLeft + R.Left);
  end;
  Invalidate;
end;

function TSketchDocumentTabs.WidthOf(Index: Integer): Integer;
begin
  if Index > High(FTitles) then Exit(NewWidth);
  Canvas.Font := Font;
  Result := EnsureRange(Canvas.TextWidth(FTitles[Index]) + 2 * Room + CloseSize + 6, Narrowest,
    Widest);
end;

function TSketchDocumentTabs.TabRect(Index: Integer): TRect;
var
  I: Integer;
begin
  Result := Rect(-FLeft, 0, 0, Height - 1);
  for I := 0 to Index - 1 do
    Inc(Result.Left, WidthOf(I));
  Result.Right := Result.Left + WidthOf(Index);
end;

function TSketchDocumentTabs.CloseRect(Index: Integer): TRect;
begin
  Result := TabRect(Index);
  Result.Left := Result.Right - CloseSize - 6;
  Result.Right := Result.Left + CloseSize;
  Result.Top := (Result.Bottom - CloseSize) div 2;
  Result.Bottom := Result.Top + CloseSize;
end;

function TSketchDocumentTabs.PartAt(X, Y: Integer; out Index: Integer): TDocumentTabPart;
var
  P: TPoint;
  I: Integer;
begin
  P := Types.Point(X, Y);
  for I := 0 to High(FTitles) do
    if PtInRect(TabRect(I), P) then
    begin
      Index := I;
      if PtInRect(CloseRect(I), P) then Exit(tpClose);
      Exit(tpTab);
    end;
  Index := -1;
  Result := tpNone;
  if (FDocuments <> nil) and PtInRect(TabRect(Length(FTitles)), P) then Result := tpNew;
end;

procedure TSketchDocumentTabs.SetLeftmost(Value: Integer);
begin
  { From the first tab to the end of the button }
  Value := EnsureRange(Value, 0,
    Max(0, TabRect(Length(FTitles)).Right + FLeft - Width));
  if Value = FLeft then Exit;
  FLeft := Value;
  Invalidate;
end;

procedure TSketchDocumentTabs.Resize;
begin
  inherited Resize;
  SetLeftmost(FLeft);
end;

procedure TSketchDocumentTabs.Paint;

  procedure Mark(const R: TRect; Cross: Boolean; Size: Integer);
  var
    X, Y: Integer;
  begin
    X := (R.Left + R.Right) div 2;
    Y := (R.Top + R.Bottom) div 2;
    if Cross then
    begin
      Canvas.MoveTo(X - Size, Y - Size);
      Canvas.LineTo(X + Size, Y + Size);
      Canvas.MoveTo(X - Size, Y + Size);
      Canvas.LineTo(X + Size, Y - Size);
      Exit;
    end;
    Canvas.MoveTo(X - Size, Y);
    Canvas.LineTo(X + Size, Y);
    Canvas.MoveTo(X, Y - Size);
    Canvas.LineTo(X, Y + Size);
  end;

var
  I: Integer;
  R, C: TRect;
  IsHot: Boolean;
begin
  Canvas.Font := Font;
  Canvas.Pen.Color := Line;
  Canvas.MoveTo(0, Height - 1);
  Canvas.LineTo(Width, Height - 1);
  for I := 0 to High(FTitles) do
  begin
    R := TabRect(I);
    if (R.Right <= 0) or (R.Left >= Width) then Continue;
    IsHot := (I = FHotIndex) and (FHot in [tpTab, tpClose]);
    Canvas.Brush.Style := bsSolid;
    if I = FShown then
      Canvas.Brush.Color := clWhite
    else if IsHot then
      Canvas.Brush.Color := Under
    else
      Canvas.Brush.Color := Color;
    { The one that is shown goes over into what is below it. }
    Canvas.FillRect(Rect(R.Left, 0, R.Right, R.Bottom + Ord(I = FShown)));
    C := CloseRect(I);
    if (I = FHotIndex) and (FHot = tpClose) then
    begin
      Canvas.Brush.Color := Line;
      Canvas.FillRect(C);
    end;
    Canvas.Pen.Color := Pale;
    if IsHot or (I = FShown) and not FDots[I] then
      Mark(C, True, 3)
    else if FDots[I] then
    begin
      Canvas.Brush.Color := Pale;
      Canvas.Ellipse(C.Left + 5, C.Top + 5, C.Right - 4, C.Bottom - 4);
    end;
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color := Pale;
    if I = FShown then Canvas.Font.Color := Ink;
    Canvas.TextRect(Rect(R.Left + Room, R.Top, C.Left - 2, R.Bottom), R.Left + Room,
      (R.Bottom - Canvas.TextHeight('Ag')) div 2, FTitles[I]);
    Canvas.Pen.Color := Line;
    Canvas.MoveTo(R.Right - 1, 0);
    Canvas.LineTo(R.Right - 1, R.Bottom);
  end;
  if FDocuments = nil then Exit;
  R := TabRect(Length(FTitles));
  if FHot = tpNew then
  begin
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Under;
    Canvas.FillRect(Rect(R.Left, 0, R.Right, R.Bottom));
  end;
  Canvas.Pen.Color := Ink;
  Mark(R, False, 5);
end;

{ The mouse }

procedure TSketchDocumentTabs.Point(X, Y: Integer);
var
  Part: TDocumentTabPart;
  Index: Integer;
  Text: string;
begin
  Part := PartAt(X, Y, Index);
  if (Part = FHot) and (Index = FHotIndex) then Exit;
  FHot := Part;
  FHotIndex := Index;
  Text := '';
  case Part of
    tpTab:
      begin
        Text := FDocuments[Index].FileName;
        if Text = '' then Text := FTitles[Index];
      end;
    tpClose: Text := '닫기';
    tpNew: Text := '새 모델';
  end;
  Hint := Text;
  Invalidate;
end;

procedure TSketchDocumentTabs.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  Point(X, Y);
  if Button <> mbLeft then Exit;
  FPressed := FHot;
  FPressedIndex := FHotIndex;
  if FPressed = tpTab then FDocuments.Index := FPressedIndex;
  Follow;
end;

procedure TSketchDocumentTabs.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  I, Target: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if (FPressed <> tpTab) or not (ssLeft in Shift) or (FDocuments = nil) then
  begin
    Point(X, Y);
    Exit;
  end;
  { It changes its place as soon as the mouse is where it would be then. }
  Target := FPressedIndex;
  for I := High(FTitles) downto 0 do
    if (I < FPressedIndex) and (X < TabRect(I).Left + WidthOf(FPressedIndex)) or
      (I > Target) and (X > TabRect(I).Left) and
      (X > TabRect(I).Right - WidthOf(FPressedIndex)) then
      Target := I;
  if Target = FPressedIndex then Exit;
  FDocuments.Move(FPressedIndex, Target);
  FPressedIndex := Target;
  Follow;
end;

procedure TSketchDocumentTabs.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Part: TDocumentTabPart;
  Index: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  Part := FPressed;
  Index := FPressedIndex;
  FPressed := tpNone;
  FPressedIndex := -1;
  Point(X, Y);
  { Only where the mouse went down }
  if (Part <> FHot) or (Index <> FHotIndex) or (FDocuments = nil) then Exit;
  case Part of
    tpClose:
      if Assigned(FOnClose) then
        FOnClose(Self, Index)
      else
        FDocuments.Close(Index);
    tpNew:
      if Assigned(FOnNew) then
        FOnNew(Self)
      else
        FDocuments.Add;
  end;
  Follow;
end;

procedure TSketchDocumentTabs.MouseLeave;
begin
  inherited MouseLeave;
  FHot := tpNone;
  FHotIndex := -1;
  Invalidate;
end;

function TSketchDocumentTabs.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  SetLeftmost(FLeft - WheelDelta div 3);
  Result := True;
end;

end.
