{ A list of the tags of a model in their folders. The boxes before the names show and hide
  them, and the triangle before a folder opens and closes it. A tag or folder that is dragged
  onto a folder goes into it, and below the last row or onto a tag without a folder it comes
  out of all of them. The box at the right of a tag has its color, and a click on it chooses
  another. }
unit Scene3D.Sketch.TagList;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Backend, Vcl.Graphics, Vcl.Controls,
  Vcl.StdCtrls, Vcl.Dialogs, Scene3D.Sketch.Model, Scene3D.Sketch.Editor, Scene3D.Sketch.Modeler;

type
  { One of the numbers is 0. }
  TTagRow = record
    Tag, Folder: Integer;
    { How many folders are around it }
    Depth: Integer;
  end;

  { Asks for another color. The answer is False when the user does not want one. }
  TPickTagColorEvent = function(Sender: TObject; Tag: Integer; var Color: TColor): Boolean
    of object;

  { The program calls UpdateTags when the model has changed. What the user does here is done
    in one step for Undo, and OnClick comes after it. }
  TSketchTagList = class(TCustomListBox)
  private
    FEditor: TSketchEditor;
    FModeler: TSketchModeler;
    FRows: array of TTagRow;
    { The row that is dragged and the one under the mouse, or -1. FTarget can be Count. }
    FDragged, FTarget: Integer;
    FPressed: TPoint;
    { The tag of the tool stTag when this was the same the last time }
    FGiven: Integer;
    FOnPickColor: TPickTagColorEvent;
    procedure DragTo(Row: Integer);
    procedure SetModeler(Value: TSketchModeler);
    function GetChecked(Row: Integer): Boolean;
    function GetRow(Row: Integer): TTagRow;
    procedure GiveTag;
    function GetChosenFolder: Integer;
    function GetChosenTag: Integer;
    { Whether it or something around it is hidden }
    function IsOff(Row: Integer): Boolean;
    function MarkLeft(Row: Integer): Integer;
    function ColorBox(Row: Integer): TRect;
    procedure PickColor(Row: Integer);
    procedure Put(Row, Folder: Integer);
    { The folder that something goes to when it is dropped on this row }
    function TargetFolder(Row: Integer): Integer;
    procedure SetChecked(Row: Integer; Value: Boolean);
  protected
    procedure Click; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    { What is chosen stays so, also when it has another row now. It is also what the tool
      stTag gives, and what this tool takes from the drawing is chosen here. }
    procedure UpdateTags;
    { Opens the folders around it and makes it the chosen one }
    procedure ChooseTag(Tag: Integer);
    procedure ChooseFolder(Folder: Integer);
    { The number of what is chosen, or 0 }
    property ChosenTag: Integer read GetChosenTag;
    property ChosenFolder: Integer read GetChosenFolder;
    property Rows[Row: Integer]: TTagRow read GetRow;
    { Whether it is shown, without the folders around it }
    property Checked[Row: Integer]: Boolean read GetChecked write SetChecked;
    { For programs without a TSketchModeler }
    property Editor: TSketchEditor read FEditor write FEditor;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    property Align;
    property Anchors;
    property BorderStyle;
    property Color default clWindow;
    property Enabled;
    property Font;
    property ItemHeight;
    property ParentColor default False;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property OnClick;
    property OnDblClick;
    { In place of the color dialog of the system }
    property OnPickColor: TPickTagColorEvent read FOnPickColor write FOnPickColor;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
  end;

implementation

const
  { From the left: the triangle of a folder, the box, and the name }
  ArrowWidth = 14;
  MarkSize = 14;
  MarkWidth = MarkSize + 6;
  DepthWidth = 14;
  { The color of a tag, and what is around it }
  ColorWidth = 18;
  ColorGap = 6;
  { The mouse has to go so far before something is dragged. }
  DragStart = 5;

constructor TSketchTagList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDragged := -1;
  FTarget := -1;
end;

procedure TSketchTagList.SetModeler(Value: TSketchModeler);
begin
  if FModeler = Value then Exit;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  FEditor := nil;
  if FModeler <> nil then
  begin
    FModeler.FreeNotification(Self);
    FEditor := FModeler.Editor;
  end;
  UpdateTags;
end;

procedure TSketchTagList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then
  begin
    FModeler := nil;
    FEditor := nil;
  end;
end;

function TSketchTagList.GetRow(Row: Integer): TTagRow;
begin
  Result := FRows[Row];
end;

function TSketchTagList.GetChosenTag: Integer;
begin
  Result := 0;
  if InRange(ItemIndex, 0, High(FRows)) then Result := FRows[ItemIndex].Tag;
end;

function TSketchTagList.GetChosenFolder: Integer;
begin
  Result := 0;
  if InRange(ItemIndex, 0, High(FRows)) then Result := FRows[ItemIndex].Folder;
end;

procedure TSketchTagList.GiveTag;
begin
  if FEditor = nil then Exit;
  FGiven := ChosenTag;
  FEditor.Tag := FGiven;
end;

procedure TSketchTagList.Click;
begin
  GiveTag;
  inherited Click;
end;

procedure TSketchTagList.UpdateTags;
var
  Old: array of TTagRow;
  Tag, Folder, I: Integer;
  Same, HasFolders: Boolean;

  { The row of what was chosen. When it is in a closed folder now, that one is chosen. }
  function ChosenRow: Integer;
  begin
    if (FEditor = nil) or (Tag > FEditor.Model.NumTags) or
      (Folder > FEditor.Model.NumTagFolders) then Exit(-1);
    while Tag + Folder > 0 do
    begin
      for Result := 0 to High(FRows) do
        if (FRows[Result].Tag = Tag) and (FRows[Result].Folder = Folder) then Exit;
      if Tag > 0 then
        Folder := FEditor.Model.Tags[Tag].Folder
      else
        Folder := FEditor.Model.TagFolders[Folder].Folder;
      Tag := 0;
    end;
    Result := -1;
  end;

  procedure Add(Tag, Folder, Depth: Integer);
  begin
    SetLength(FRows, Length(FRows) + 1);
    FRows[High(FRows)].Tag := Tag;
    FRows[High(FRows)].Folder := Folder;
    FRows[High(FRows)].Depth := Depth;
  end;

  { Folders come first, as in SketchUp. }
  procedure AddInside(Around, Depth: Integer);
  var
    I: Integer;
  begin
    for I := 1 to FEditor.Model.NumTagFolders do
      if FEditor.Model.TagFolders[I].Folder = Around then
      begin
        Add(0, I, Depth);
        if not FEditor.Model.TagFolders[I].Closed then AddInside(I, Depth + 1);
      end;
    for I := 1 to FEditor.Model.NumTags do
      if FEditor.Model.Tags[I].Folder = Around then Add(I, 0, Depth);
  end;

  function NameOf(const Row: TTagRow): string;
  begin
    if Row.Folder > 0 then
      Result := FEditor.Model.TagFolders[Row.Folder].Name
    else
      Result := FEditor.Model.Tags[Row.Tag].Name;
  end;

begin
  Tag := ChosenTag;
  Folder := ChosenFolder;
  Old := FRows;
  FRows := nil;
  HasFolders := (FEditor <> nil) and (FEditor.Model.NumTagFolders > 0);
  if FEditor <> nil then AddInside(0, 0);
  { There is no room for triangles without folders. }
  if not HasFolders then
    for I := 0 to High(FRows) do
      FRows[I].Depth := -1;
  Same := (Length(Old) = Length(FRows)) and (Items.Count = Length(FRows));
  for I := 0 to High(FRows) do
    Same := Same and (Old[I].Tag = FRows[I].Tag) and (Old[I].Folder = FRows[I].Folder) and
      (Items[I] = NameOf(FRows[I]));
  if not Same then
  begin
    FDragged := -1;
    FTarget := -1;
    Items.BeginUpdate;
    try
      Items.Clear;
      for I := 0 to High(FRows) do
        Items.Add(NameOf(FRows[I]));
    finally
      Items.EndUpdate;
    end;
    ItemIndex := ChosenRow;
  end;
  if (FEditor <> nil) and (FEditor.Tag <> FGiven) and (FEditor.Tag <> ChosenTag) then
  begin
    FGiven := FEditor.Tag;
    if FGiven > 0 then
      ChooseTag(FGiven)
    else
      ItemIndex := -1;
  end
  else
    GiveTag;
  Invalidate;
end;

procedure TSketchTagList.ChooseTag(Tag: Integer);
var
  Around, I: Integer;
begin
  Around := FEditor.Model.Tags[Tag].Folder;
  while Around > 0 do
  begin
    FEditor.Model.CloseTagFolder(Around, False);
    Around := FEditor.Model.TagFolders[Around].Folder;
  end;
  UpdateTags;
  for I := 0 to High(FRows) do
    if FRows[I].Tag = Tag then ItemIndex := I;
  GiveTag;
end;

procedure TSketchTagList.ChooseFolder(Folder: Integer);
var
  Around, I: Integer;
begin
  Around := FEditor.Model.TagFolders[Folder].Folder;
  while Around > 0 do
  begin
    FEditor.Model.CloseTagFolder(Around, False);
    Around := FEditor.Model.TagFolders[Around].Folder;
  end;
  UpdateTags;
  for I := 0 to High(FRows) do
    if FRows[I].Folder = Folder then ItemIndex := I;
  GiveTag;
end;

function TSketchTagList.GetChecked(Row: Integer): Boolean;
begin
  if FRows[Row].Folder > 0 then
    Result := not FEditor.Model.TagFolders[FRows[Row].Folder].Hidden
  else
    Result := not FEditor.Model.Tags[FRows[Row].Tag].Hidden;
end;

function TSketchTagList.IsOff(Row: Integer): Boolean;
begin
  if FRows[Row].Folder > 0 then
    Result := FEditor.Model.IsFolderOff(FRows[Row].Folder)
  else
    Result := FEditor.Model.IsOff(FRows[Row].Tag);
end;

procedure TSketchTagList.SetChecked(Row: Integer; Value: Boolean);
var
  Tag: TSketchTag;
  Folder: TSketchTagFolder;
begin
  if Checked[Row] = Value then Exit;
  FEditor.BeginStep;
  if FRows[Row].Folder > 0 then
  begin
    Folder := FEditor.Model.TagFolders[FRows[Row].Folder];
    Folder.Hidden := not Value;
    FEditor.Model.ChangeTagFolder(FRows[Row].Folder, Folder);
  end
  else
  begin
    Tag := FEditor.Model.Tags[FRows[Row].Tag];
    Tag.Hidden := not Value;
    FEditor.Model.ChangeTag(FRows[Row].Tag, Tag);
  end;
  FEditor.EndStep;
  Invalidate;
end;

function TSketchTagList.TargetFolder(Row: Integer): Integer;
begin
  Result := 0;
  if not InRange(Row, 0, High(FRows)) then Exit;
  Result := FRows[Row].Folder;
  if Result = 0 then Result := FEditor.Model.Tags[FRows[Row].Tag].Folder;
end;

procedure TSketchTagList.Put(Row, Folder: Integer);
var
  Tag: TSketchTag;
  Moved: TSketchTagFolder;
  Around: Integer;
begin
  if FRows[Row].Tag > 0 then
  begin
    Tag := FEditor.Model.Tags[FRows[Row].Tag];
    if Tag.Folder = Folder then Exit;
    Tag.Folder := Folder;
    FEditor.BeginStep;
    FEditor.Model.ChangeTag(FRows[Row].Tag, Tag);
  end
  else
  begin
    { Not into itself }
    Around := Folder;
    while Around > 0 do
    begin
      if Around = FRows[Row].Folder then Exit;
      Around := FEditor.Model.TagFolders[Around].Folder;
    end;
    Moved := FEditor.Model.TagFolders[FRows[Row].Folder];
    if Moved.Folder = Folder then Exit;
    Moved.Folder := Folder;
    FEditor.BeginStep;
    FEditor.Model.ChangeTagFolder(FRows[Row].Folder, Moved);
  end;
  FEditor.EndStep;
  UpdateTags;
  Click;
end;

function TSketchTagList.MarkLeft(Row: Integer): Integer;
begin
  Result := 4;
  if FRows[Row].Depth >= 0 then Inc(Result, ArrowWidth + FRows[Row].Depth * DepthWidth);
end;

{ Where the color of a tag is, and nothing for a folder }
function TSketchTagList.ColorBox(Row: Integer): TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if FRows[Row].Tag = 0 then Exit;
  Result := ItemRect(Row);
  Dec(Result.Right, ColorGap);
  Result.Left := Result.Right - ColorWidth;
  Inc(Result.Top, 3);
  Dec(Result.Bottom, 3);
end;

procedure TSketchTagList.PickColor(Row: Integer);
var
  Color: TColor;
  Tag: TSketchTag;
  Dialog: TColorDialog;
  Picked: Boolean;
begin
  Tag := FEditor.Model.Tags[FRows[Row].Tag];
  Color := TColor(Tag.Color);
  if Assigned(FOnPickColor) then
    Picked := FOnPickColor(Self, FRows[Row].Tag, Color)
  else
  begin
    Dialog := TColorDialog.Create(Self);
    try
      Dialog.Color := Color;
      Picked := Dialog.Execute;
      Color := Dialog.Color;
    finally
      Dialog.Free;
    end;
  end;
  if not Picked or (LongWord(ColorToRGB(Color)) = Tag.Color) then Exit;
  Tag.Color := LongWord(ColorToRGB(Color));
  FEditor.BeginStep;
  FEditor.Model.ChangeTag(FRows[Row].Tag, Tag);
  FEditor.EndStep;
  Invalidate;
  Click;
end;

procedure TSketchTagList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if InRange(ItemIndex, 0, High(FRows)) then
    case Key of
      vkSpace:
        begin
          Checked[ItemIndex] := not Checked[ItemIndex];
          Key := 0;
          Click;
        end;
      vkLeft, vkRight:
        if ChosenFolder > 0 then
        begin
          FEditor.Model.CloseTagFolder(ChosenFolder, Key = vkLeft);
          UpdateTags;
          Key := 0;
        end;
    end;
  inherited KeyDown(Key, Shift);
end;

procedure TSketchTagList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Row, Left: Integer;
begin
  Row := ItemAtPos(Point(X, Y), True);
  inherited MouseDown(Button, Shift, X, Y);
  { OnClick could have changed the rows. }
  if (Button <> mbLeft) or (ssDouble in Shift) or not InRange(Row, 0, High(FRows)) then Exit;
  Left := MarkLeft(Row);
  if (X >= Left) and (X < Left + MarkWidth) then
  begin
    Checked[Row] := not Checked[Row];
    Click;
  end
  else if (X < Left) and (X >= Left - ArrowWidth) and (FRows[Row].Folder > 0) then
  begin
    FEditor.Model.CloseTagFolder(FRows[Row].Folder,
      not FEditor.Model.TagFolders[FRows[Row].Folder].Closed);
    UpdateTags;
  end
  else if PtInRect(ColorBox(Row), Point(X, Y)) then
    PickColor(Row)
  else
  begin
    FDragged := Row;
    FPressed := Point(X, Y);
  end;
end;

procedure TSketchTagList.DragTo(Row: Integer);
begin
  if FTarget = Row then Exit;
  FTarget := Row;
  Invalidate;
end;

procedure TSketchTagList.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  Row: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if (FDragged < 0) or not (ssLeft in Shift) then Exit;
  if (FTarget < 0) and (Max(Abs(X - FPressed.X), Abs(Y - FPressed.Y)) < DragStart) then Exit;
  Row := ItemAtPos(Point(X, Y), True);
  if Row < 0 then Row := Count;
  DragTo(Row);
end;

procedure TSketchTagList.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Dragged, Target: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  Dragged := FDragged;
  Target := FTarget;
  FDragged := -1;
  DragTo(-1);
  if (Dragged >= 0) and (Target >= 0) and (Target <> Dragged) and
    PtInRect(ClientRect, Point(X, Y)) then
    Put(Dragged, TargetFolder(Target));
end;

procedure TSketchTagList.PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean);
var
  Row: TRect;
  Size, X, Y: Integer;
begin
  if Index > High(FRows) then Exit;
  Row := R;
  Row.Left := R.Left + MarkLeft(Index);
  if not IsSelected and IsOff(Index) then Canvas.Font.Color := clGrayText;
  if FRows[Index].Folder > 0 then
  begin
    X := Row.Left - ArrowWidth + 5;
    Y := (R.Top + R.Bottom) div 2;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Canvas.Font.Color;
    Canvas.Pen.Color := Canvas.Font.Color;
    if FEditor.Model.TagFolders[FRows[Index].Folder].Closed then
      Canvas.Polygon([Point(X - 1, Y - 4), Point(X + 3, Y), Point(X - 1, Y + 4)])
    else
      Canvas.Polygon([Point(X - 4, Y - 2), Point(X + 4, Y - 2), Point(X, Y + 2)]);
  end;
  { Some space stays between the marks of low rows. }
  Size := Min(MarkSize, R.Bottom - R.Top - 4);
  DrawCheckMark(Canvas, Bounds(Row.Left + (MarkSize - Size) div 2,
    (R.Top + R.Bottom - Size) div 2, Size, Size), Checked[Index]);
  Canvas.Brush.Style := bsClear;
  Inc(Row.Left, MarkWidth - 4);
  if FRows[Index].Tag > 0 then Dec(Row.Right, ColorWidth + ColorGap);
  inherited PaintRow(Index, Row, IsSelected);
  if FRows[Index].Tag > 0 then
  begin
    Canvas.Pen.Color := clBtnShadow;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := TColor(FEditor.Model.Tags[FRows[Index].Tag].Color);
    Row := ColorBox(Index);
    Canvas.Rectangle(Row.Left, Row.Top, Row.Right, Row.Bottom);
  end;
  { Where something that is dragged goes to }
  if (FTarget = Index) and (FTarget <> FDragged) and (TargetFolder(Index) > 0) then
  begin
    Canvas.Pen.Color := clHighlight;
    Canvas.Brush.Style := bsClear;
    Canvas.Rectangle(R.Left, R.Top, R.Right, R.Bottom);
  end;
end;

end.
