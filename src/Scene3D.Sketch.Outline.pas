{ All groups and components of a model as a tree. A click selects one, wherever it is, and opens
  what it is in. The triangle before a row shows what is inside, the eye at the right hides and
  shows, and a row that is dragged onto another one goes into it. }
unit Scene3D.Sketch.Outline;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, Generics.Collections, Generics.Defaults, System.UITypes,
  Vcl.Backend, Vcl.Graphics, Vcl.Controls, Vcl.StdCtrls, Scene3D.Sketch.Model,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Modeler;

type
  TOutlineRow = record
    { Where it is, see TSketchModel.OpenPath }
    Path: TIndexes;
    Name: string;
    IsGroup, Hidden, Locked: Boolean;
    { Something around it or its tag hides it. }
    Off: Boolean;
    { There is something in it, and that is shown below it. }
    HasMore, Open: Boolean;
    { Tells it from the others when some of them are gone }
    Key: string;
  end;

  { The program calls UpdateOutline when the model has changed. What the user does here is done
    in one step for Undo, and OnClick comes after it. }
  TSketchOutline = class(TCustomListBox)
  private
    FEditor: TSketchEditor;
    FModeler: TSketchModeler;
    FRows: array of TOutlineRow;
    { The keys of what was opened here }
    FOpened: TStringList;
    FSearch: string;
    { What the rows were made of }
    FChange, FDocument: Integer;
    FOpenPath: TIndexes;
    FHasRows: Boolean;
    { The last selection that MakeVisible was called for }
    FRevision: Integer;
    { Where a selection of several begins }
    FFirst: Integer;
    FDragged, FTarget: Integer;
    FPressed: TPoint;
    { A click on one of several that are selected. It can be the beginning of a drag, and
      selects only this one when it is not. }
    FWaits: Boolean;
    FEdit: TEdit;
    FEdited: TIndexes;
    procedure Build;
    procedure Fill;
    function EyeBox(Row: Integer): TRect;
    function GetRow(Row: Integer): TOutlineRow;
    function MarkLeft(Row: Integer): Integer;
    function RowOf(const Path: TIndexes): Integer;
    procedure SetModeler(Value: TSketchModeler);
    procedure SetOpened(Row: Integer; Value: Boolean);
    procedure SetSearch(const Value: string);
    procedure DragTo(Row: Integer);
    procedure EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditExit(Sender: TObject);
    procedure EndEdit(Keep: Boolean);
    { Does something that can give parts other numbers, and keeps what is open }
    procedure BeginKeep(out Paths: TIndexLists);
    procedure EndKeep(const Paths: TIndexLists);
    function KeyAt(const Path: TIndexes): string;
    procedure SelectRows(First, Last: Integer);
  protected
    procedure DblClick; override;
    function IsRowSelected(Index: Integer): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { It costs little when the model is the same. }
    procedure UpdateOutline;
    { The paths of what is selected, in the order of the rows }
    function SelectedPaths: TIndexLists;
    { Lets the user write another name into the row }
    procedure EditName(Row: Integer);
    procedure ToggleHidden(Row: Integer);
    { Shows what is in all rows that are shown now, or closes everything }
    procedure OpenAll;
    procedure CloseAll;
    property Rows[Row: Integer]: TOutlineRow read GetRow;
    property Opened[Row: Integer]: Boolean write SetOpened;
    { Shows only what has this in its name, with all that is around it }
    property Search: string read FSearch write SetSearch;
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
    property ItemHeight default 20;
    property ParentColor default False;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property OnClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
  end;

implementation

const
  { From the left: the triangle, the mark of a group or component, and the name }
  ArrowWidth = 14;
  MarkWidth = 16;
  DepthWidth = 14;
  EyeWidth = 22;
  LockWidth = 14;
  { The mouse has to go so far before something is dragged. }
  DragStart = 5;
  { A search can find the same thing in very many copies. }
  MaxRows = 20000;

type
  { For the order of the rows }
  TNamedPlace = record
    Name: string;
    Index: Integer;
    { How many before it are of the same part }
    Number: Integer;
  end;

function CompareNamed(const A, B: TNamedPlace): Integer;
begin
  Result := AnsiCompareText(A.Name, B.Name);
  if Result = 0 then Result := A.Index - B.Index;
end;

function SamePath(const A, B: TIndexes): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  for I := 0 to High(A) do
    if Result and (A[I] <> B[I]) then Exit(False);
end;

{ A component whose place has a name of its own shows both, as SketchUp does it. }
function NameOf(const Place: TSketchPlace; const Part: TSketchPart): string;
begin
  Result := Place.Name;
  if Part.IsGroup then
  begin
    if Result = '' then Result := Part.Name;
    if Result = '' then Result := '그룹';
  end
  else if Result = '' then
    Result := Part.Name
  else if Result <> Part.Name then
    Result := Format('%s <%s>', [Result, Part.Name]);
end;

constructor TSketchOutline.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOpened := TStringList.Create;
  FOpened.Sorted := True;
  FOpened.Duplicates := dupIgnore;
  FDragged := -1;
  FTarget := -1;
  FFirst := -1;
  ItemHeight := 20;
  { The program gives the keyboard back to the drawing. }
  AlwaysHighlight := True;
end;

destructor TSketchOutline.Destroy;
begin
  FEditor := nil;
  FOpened.Free;
  inherited Destroy;
end;

procedure TSketchOutline.SetModeler(Value: TSketchModeler);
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
  FHasRows := False;
  UpdateOutline;
end;

procedure TSketchOutline.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then
  begin
    FModeler := nil;
    FEditor := nil;
  end;
end;

function TSketchOutline.GetRow(Row: Integer): TOutlineRow;
begin
  Result := FRows[Row];
end;

function TSketchOutline.RowOf(const Path: TIndexes): Integer;
begin
  for Result := 0 to High(FRows) do
    if SamePath(FRows[Result].Path, Path) then Exit;
  Result := -1;
end;

procedure TSketchOutline.Fill;
var
  Model: TSketchModel;
  { Whether something in a part has a name that is searched: 1 is yes, and 2 is no. }
  Known: TArray<Byte>;
  Wanted: string;
  Searches: Boolean;

  function Fits(const Name: string): Boolean;
  begin
    Result := Pos(Wanted, AnsiLowerCase(Name)) > 0;
  end;

  function HasInside(Part: Integer): Boolean;
  var
    I: Integer;
    Places: TSketchPlaces;
  begin
    if Known[Part] = 0 then
    begin
      Known[Part] := 2;
      Places := Model.Parts[Part].Content.Places;
      for I := 0 to High(Places) do
        if not Places[I].Dead and (Fits(NameOf(Places[I], Model.Parts[Places[I].Part])) or
          HasInside(Places[I].Part)) then
        begin
          Known[Part] := 1;
          Break;
        end;
    end;
    Result := Known[Part] = 1;
  end;

  procedure Add(const Places: TSketchPlaces; const Around: TIndexes; const Key: string;
    Off: Boolean);
  var
    List: TArray<TNamedPlace>;
    Numbers: TDictionary<Integer, Integer>;
    I, N, Number: Integer;
    Place: TSketchPlace;
    Part: TSketchPart;
    Row: TOutlineRow;
    IsOpen: Boolean;
  begin
    List := nil;
    SetLength(List, Length(Places));
    N := 0;
    Numbers := TDictionary<Integer, Integer>.Create;
    try
      for I := 0 to High(Places) do
      begin
        if Places[I].Dead then Continue;
        if not Numbers.TryGetValue(Places[I].Part, Number) then Number := 0;
        Numbers.AddOrSetValue(Places[I].Part, Number + 1);
        List[N].Name := NameOf(Places[I], Model.Parts[Places[I].Part]);
        List[N].Index := I;
        List[N].Number := Number;
        if Searches and not Fits(List[N].Name) and not HasInside(Places[I].Part) then Continue;
        Inc(N);
      end;
    finally
      Numbers.Free;
    end;
    SetLength(List, N);
    TArrayHelper<TNamedPlace>.Sort(List, TComparer<TNamedPlace>.Construct(CompareNamed));
    for I := 0 to High(List) do
    begin
      if Length(FRows) >= MaxRows then Exit;
      Place := Places[List[I].Index];
      Part := Model.Parts[Place.Part];
      Row := Default(TOutlineRow);
      Row.Path := Around + [List[I].Index];
      Row.Name := List[I].Name;
      Row.IsGroup := Part.IsGroup;
      Row.Hidden := Place.Hidden;
      Row.Locked := Place.Locked;
      Row.Off := Off or Place.Off;
      Row.HasMore := Part.Content.Places <> nil;
      Row.Key := Format('%s%d:%d/', [Key, Place.Part, List[I].Number]);
      { What is worked in is always seen. }
      IsOpen := Row.HasMore and ((FOpened.IndexOf(Row.Key) >= 0) or
        (Length(FOpenPath) >= Length(Row.Path)) and
        SamePath(System.Copy(FOpenPath, 0, Length(Row.Path)), Row.Path));
      if Searches then IsOpen := Row.HasMore and HasInside(Place.Part);
      Row.Open := IsOpen;
      N := Length(FRows);
      SetLength(FRows, N + 1);
      FRows[N] := Row;
      if IsOpen then
        Add(Part.Content.Places, Row.Path, Row.Key, Row.Off or Row.Hidden);
    end;
  end;

begin
  FRows := nil;
  if FEditor = nil then Exit;
  Model := FEditor.Model;
  Known := nil;
  SetLength(Known, Model.NumParts);
  Wanted := AnsiLowerCase(Trim(FSearch));
  Searches := Wanted <> '';
  if Model.NumOpen > 0 then
    Add(Model.OpenPartAt(0).Outer.Places, nil, '', False)
  else
    Add(Model.Content.Places, nil, '', False);
end;

procedure TSketchOutline.Build;
var
  I, Top: Integer;
begin
  Top := TopIndex;
  FDragged := -1;
  FTarget := -1;
  Fill;
  Items.BeginUpdate;
  try
    Items.Clear;
    for I := 0 to High(FRows) do
      Items.Add(FRows[I].Name);
  finally
    Items.EndUpdate;
  end;
  TopIndex := Top;
  Invalidate;
end;

procedure TSketchOutline.UpdateOutline;
var
  I: Integer;
  Path: TIndexes;
begin
  if (FEditor <> nil) and FEditor.Model.Changing then Exit;
  Path := nil;
  if FEditor <> nil then
  begin
    if FEditor.Model.Document <> FDocument then
    begin
      FHasRows := False;
      FOpened.Clear;
      FDocument := FEditor.Model.Document;
      EndEdit(False);
    end;
    Path := FEditor.Model.OpenPath;
    { Undo can bring back a part that was worked in before the change. }
    if (FEditor.Model.Changes <> FChange) or not SamePath(Path, FOpenPath) then
      FHasRows := False;
    FChange := FEditor.Model.Changes;
  end;
  if not FHasRows then
  begin
    FOpenPath := Path;
    Build;
    FHasRows := True;
  end;
  if (FEditor <> nil) and (FEditor.Model.Revision <> FRevision) then
  begin
    FRevision := FEditor.Model.Revision;
    for I := 0 to High(FRows) do
      if IsRowSelected(I) then
      begin
        { A click here has set it already. }
        if not InRange(ItemIndex, 0, High(FRows)) or not IsRowSelected(ItemIndex) then
        begin
          ItemIndex := I;
          MakeVisible(I);
        end;
        Break;
      end;
    Invalidate;
  end;
end;

function TSketchOutline.IsRowSelected(Index: Integer): Boolean;
var
  Path: TIndexes;
begin
  Result := False;
  if (FEditor = nil) or (Index > High(FRows)) then Exit;
  Path := FRows[Index].Path;
  Result := (High(Path) = Length(FOpenPath)) and (High(Path) = FEditor.Model.NumOpen) and
    SamePath(System.Copy(Path, 0, High(Path)), FOpenPath) and
    (Path[High(Path)] < FEditor.Model.NumPlaces) and
    FEditor.Model.Places[Path[High(Path)]].Selected;
end;

function TSketchOutline.SelectedPaths: TIndexLists;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(FRows) do
    if IsRowSelected(I) then Result := Result + [FRows[I].Path];
end;

procedure TSketchOutline.SetSearch(const Value: string);
begin
  if Value = FSearch then Exit;
  FSearch := Value;
  FHasRows := False;
  UpdateOutline;
end;

procedure TSketchOutline.SetOpened(Row: Integer; Value: Boolean);
var
  Key: string;
  I: Integer;
begin
  Key := FRows[Row].Key;
  if Value then
    FOpened.Add(Key)
  else
  begin
    I := FOpened.IndexOf(Key);
    if I >= 0 then FOpened.Delete(I);
  end;
  FHasRows := False;
  UpdateOutline;
end;

procedure TSketchOutline.OpenAll;
var
  I: Integer;
begin
  for I := 0 to High(FRows) do
    if FRows[I].HasMore then FOpened.Add(FRows[I].Key);
  FHasRows := False;
  UpdateOutline;
end;

procedure TSketchOutline.CloseAll;
begin
  FOpened.Clear;
  FHasRows := False;
  UpdateOutline;
end;

{ The key that the row with this path would have }
function TSketchOutline.KeyAt(const Path: TIndexes): string;
var
  Places: TSketchPlaces;
  I, J, Number: Integer;
begin
  Result := '';
  if FEditor.Model.NumOpen > 0 then
    Places := FEditor.Model.OpenPartAt(0).Outer.Places
  else
    Places := FEditor.Model.Content.Places;
  for I := 0 to High(Path) do
  begin
    if Path[I] > High(Places) then Exit;
    Number := 0;
    for J := 0 to Path[I] - 1 do
      if not Places[J].Dead and (Places[J].Part = Places[Path[I]].Part) then Inc(Number);
    Result := Format('%s%d:%d/', [Result, Places[Path[I]].Part, Number]);
    Places := FEditor.Model.Parts[Places[Path[I]].Part].Content.Places;
  end;
end;

procedure TSketchOutline.BeginKeep(out Paths: TIndexLists);
var
  I: Integer;
begin
  Paths := nil;
  if FSearch <> '' then Exit;
  for I := 0 to High(FRows) do
    if FOpened.IndexOf(FRows[I].Key) >= 0 then Paths := Paths + [FRows[I].Path];
end;

procedure TSketchOutline.EndKeep(const Paths: TIndexLists);
var
  I: Integer;
begin
  for I := 0 to High(Paths) do
    FOpened.Add(KeyAt(Paths[I]));
  FHasRows := False;
  UpdateOutline;
end;

procedure TSketchOutline.ToggleHidden(Row: Integer);
var
  Paths, Kept: TIndexLists;
begin
  { All that is selected goes with it. }
  Paths := nil;
  if IsRowSelected(Row) then Paths := SelectedPaths;
  if Paths = nil then Paths := [FRows[Row].Path];
  BeginKeep(Kept);
  FEditor.HideAt(Paths, not FRows[Row].Hidden);
  EndKeep(Kept);
end;

{ Those of what is around both of them }
procedure TSketchOutline.SelectRows(First, Last: Integer);
var
  Paths: TIndexLists;
  Around: TIndexes;
  I: Integer;
begin
  Around := System.Copy(FRows[Last].Path, 0, High(FRows[Last].Path));
  Paths := [FRows[Last].Path];
  for I := Min(First, Last) to Max(First, Last) do
    if (I <> Last) and SamePath(System.Copy(FRows[I].Path, 0, High(FRows[I].Path)), Around) then
      Paths := Paths + [FRows[I].Path];
  FEditor.SelectPlaces(Paths);
end;

{ The name }

procedure TSketchOutline.EditName(Row: Integer);
var
  R: TRect;
  Place: TSketchPlace;
begin
  if not InRange(Row, 0, High(FRows)) or FRows[Row].Locked or
    not FEditor.Model.FindPlace(FRows[Row].Path, Place) then Exit;
  MakeVisible(Row);
  if FEdit = nil then
  begin
    FEdit := TEdit.Create(Self);
    FEdit.Visible := False;
    FEdit.Parent := Self;
    FEdit.OnKeyDown := EditKeyDown;
    FEdit.OnExit := EditExit;
  end;
  FEdited := FRows[Row].Path;
  R := ItemRect(Row);
  R.Left := MarkLeft(Row) + MarkWidth;
  { The eye beside it stays, and so does the frame of the list. }
  FEdit.SetBounds(R.Left - 2, Max(R.Top - 1, 1), EyeBox(Row).Left - R.Left, ItemHeight + 2);
  if Place.Name <> '' then
    FEdit.Text := Place.Name
  else
    FEdit.Text := FEditor.Model.Parts[Place.Part].Name;
  FEdit.Visible := True;
  FEdit.SelectAll;
  if FEdit.CanFocus then FEdit.SetFocus;
end;

procedure TSketchOutline.EndEdit(Keep: Boolean);
var
  Path: TIndexes;
  Kept: TIndexLists;
begin
  if FEdited = nil then Exit;
  Path := FEdited;
  { Hiding it is leaving it, too. }
  FEdited := nil;
  FEdit.Visible := False;
  if not Keep then Exit;
  BeginKeep(Kept);
  FEditor.NameAt(Path, Trim(FEdit.Text));
  EndKeep(Kept);
end;

procedure TSketchOutline.EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if not (Key in [vkReturn, vkEscape]) then Exit;
  EndEdit(Key = vkReturn);
  Key := 0;
  Click;
end;

procedure TSketchOutline.EditExit(Sender: TObject);
begin
  EndEdit(True);
end;

{ The mouse and the keyboard }

function TSketchOutline.MarkLeft(Row: Integer): Integer;
begin
  Result := 4 + ArrowWidth + High(FRows[Row].Path) * DepthWidth;
end;

function TSketchOutline.EyeBox(Row: Integer): TRect;
begin
  Result := ItemRect(Row);
  Result.Left := Result.Right - EyeWidth;
end;

procedure TSketchOutline.DblClick;
begin
  inherited DblClick;
  if FTarget >= 0 then Exit;
  FDragged := -1;
  FWaits := False;
  EditName(ItemIndex);
end;

procedure TSketchOutline.KeyDown(var Key: Word; Shift: TShiftState);
var
  Old, Row: Integer;
  Around: TIndexes;
begin
  Old := ItemIndex;
  if InRange(Old, 0, High(FRows)) then
    case Key of
      vkF2, vkReturn:
        begin
          EditName(Old);
          Key := 0;
        end;
      vkRight:
        begin
          if FRows[Old].HasMore and not FRows[Old].Open then Opened[Old] := True;
          Key := 0;
        end;
      vkLeft:
        begin
          Key := 0;
          if FRows[Old].Open and (FOpened.IndexOf(FRows[Old].Key) >= 0) then
            Opened[Old] := False
          else
          begin
            Around := System.Copy(FRows[Old].Path, 0, High(FRows[Old].Path));
            Row := RowOf(Around);
            if Row >= 0 then
            begin
              ItemIndex := Row;
              FEditor.SelectPlaces([Around]);
              UpdateOutline;
            end;
          end;
        end;
    end;
  Old := ItemIndex;
  inherited KeyDown(Key, Shift);
  if (ItemIndex <> Old) and InRange(ItemIndex, 0, High(FRows)) then
  begin
    FFirst := ItemIndex;
    FEditor.SelectPlaces([FRows[ItemIndex].Path]);
    UpdateOutline;
  end;
end;

procedure TSketchOutline.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Row, Left, I: Integer;
  Path: TIndexes;
  Paths: TIndexLists;
begin
  EndEdit(True);
  Row := ItemAtPos(Point(X, Y), True);
  inherited MouseDown(Button, Shift, X, Y);
  FWaits := False;
  if (FEditor = nil) or (ssDouble in Shift) then Exit;
  if not InRange(Row, 0, High(FRows)) then
  begin
    if (Button = mbLeft) and (Row < 0) then FEditor.SelectPlaces([]);
    Exit;
  end;
  Path := FRows[Row].Path;
  if Button <> mbLeft then
  begin
    { The menu is for what is below the mouse. }
    if (Button = mbRight) and not IsRowSelected(Row) then
    begin
      FEditor.SelectPlaces([Path]);
      UpdateOutline;
      ItemIndex := RowOf(Path);
    end;
    Exit;
  end;
  Left := MarkLeft(Row);
  if PtInRect(EyeBox(Row), Point(X, Y)) then
  begin
    ToggleHidden(Row);
    Exit;
  end;
  if (X < Left) and (X >= Left - ArrowWidth) and FRows[Row].HasMore then
  begin
    Opened[Row] := not FRows[Row].Open;
    Exit;
  end;
  if (ssShift in Shift) and InRange(FFirst, 0, High(FRows)) then
    SelectRows(FFirst, Row)
  else if Shift * [ssCtrl, ssCommand] <> [] then
  begin
    Paths := SelectedPaths;
    if IsRowSelected(Row) then
    begin
      for I := High(Paths) downto 0 do
        if SamePath(Paths[I], Path) then Delete(Paths, I, 1);
    end
    else
      Paths := [Path] + Paths;
    FEditor.SelectPlaces(Paths);
    FFirst := Row;
  end
  else
  begin
    FFirst := Row;
    if IsRowSelected(Row) and (Length(SelectedPaths) > 1) then
      FWaits := True
    else
      FEditor.SelectPlaces([Path]);
  end;
  UpdateOutline;
  { What was opened can have moved it. }
  Row := RowOf(Path);
  ItemIndex := Row;
  FFirst := RowOf(Path);
  FDragged := Row;
  FPressed := Point(X, Y);
end;

procedure TSketchOutline.DragTo(Row: Integer);
begin
  if FTarget = Row then Exit;
  FTarget := Row;
  Invalidate;
end;

procedure TSketchOutline.MouseMove(Shift: TShiftState; X, Y: Integer);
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

procedure TSketchOutline.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Dragged, Target, I: Integer;
  Paths, Kept, Moved: TIndexLists;
  Path, Goal, Open: TIndexes;
  Waits: Boolean;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  Dragged := FDragged;
  Target := FTarget;
  Waits := FWaits;
  FWaits := False;
  FDragged := -1;
  DragTo(-1);
  if not InRange(Dragged, 0, High(FRows)) then Exit;
  Path := FRows[Dragged].Path;
  if Target < 0 then
  begin
    if Waits then FEditor.SelectPlaces([Path]);
    Exit;
  end;
  if (Target = Dragged) or not PtInRect(ClientRect, Point(X, Y)) then Exit;
  Paths := SelectedPaths;
  if not IsRowSelected(Dragged) then Paths := [Path];
  Goal := nil;
  if Target <= High(FRows) then Goal := FRows[Target].Path;
  BeginKeep(Kept);
  if FEditor.MoveInto(Paths, Goal, Moved) then
  begin
    { The numbers of others are different now, so that only the keys tell what was open. }
    FHasRows := False;
    if Goal <> nil then FOpened.Add(KeyAt(System.Copy(Moved[0], 0, High(Moved[0]))));
    { Out of what is open, the user goes with it. }
    Open := FEditor.Model.OpenPath;
    if (Length(Goal) < Length(Open)) and
      SamePath(System.Copy(Open, 0, Length(Goal)), Goal) then FEditor.SelectPlaces(Moved);
    UpdateOutline;
    I := RowOf(Moved[0]);
    if I >= 0 then
    begin
      ItemIndex := I;
      MakeVisible(I);
    end;
  end;
  Click;
end;

procedure TSketchOutline.PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean);
var
  Row, Box: TRect;
  X, Y, I: Integer;
  Name: TColor;
  IsOpenPart: Boolean;
begin
  if Index > High(FRows) then Exit;
  with FRows[Index] do
  begin
    if not IsSelected and (Hidden or Off) then Canvas.Font.Color := clGrayText;
    IsOpenPart := (Length(FOpenPath) = Length(Path)) and SamePath(Path, FOpenPath);
    if IsOpenPart then Canvas.Font.Style := [fsBold];
  end;
  Name := Canvas.Font.Color;
  Y := (R.Top + R.Bottom) div 2;
  X := R.Left + MarkLeft(Index) - ArrowWidth + 5;
  Canvas.Pen.Color := Name;
  Canvas.Pen.Width := 1;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Name;
  if FRows[Index].HasMore then
    if FRows[Index].Open then
      Canvas.Polygon([Point(X - 4, Y - 2), Point(X + 4, Y - 2), Point(X, Y + 2)])
    else
      Canvas.Polygon([Point(X - 1, Y - 4), Point(X + 3, Y), Point(X - 1, Y + 4)]);
  { A group is one box, and a component is four of them. }
  X := R.Left + MarkLeft(Index);
  Box := Rect(X, Y - 5, X + 11, Y + 6);
  if FRows[Index].IsGroup then
    Canvas.Rectangle(Box.Left, Box.Top, Box.Right, Box.Bottom)
  else
    for I := 0 to 3 do
      Canvas.FillRect(Bounds(Box.Left + I mod 2 * 6, Box.Top + I div 2 * 6, 5, 5));
  Row := R;
  Row.Left := X + MarkWidth - 4;
  Row.Right := R.Right - EyeWidth;
  if FRows[Index].Locked then Dec(Row.Right, LockWidth);
  Canvas.Brush.Style := bsClear;
  inherited PaintRow(Index, Row, IsSelected);
  if FRows[Index].Locked then
  begin
    X := Row.Right + 2;
    Canvas.Arc(X + 1, Y - 6, X + 8, Y + 3, X + 8, Y - 1, X + 1, Y - 1);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Name;
    Canvas.FillRect(Rect(X, Y - 1, X + 9, Y + 5));
    Canvas.Brush.Style := bsClear;
  end;
  { The eye }
  Box := Rect(R.Right - EyeWidth + 4, Y - 4, R.Right - 4, Y + 5);
  Canvas.Ellipse(Box.Left, Box.Top, Box.Right, Box.Bottom);
  if FRows[Index].Hidden then
  begin
    Canvas.MoveTo(Box.Left + 1, Box.Bottom);
    Canvas.LineTo(Box.Right - 1, Box.Top - 1);
  end
  else
  begin
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := Name;
    X := (Box.Left + Box.Right) div 2;
    Canvas.Ellipse(X - 2, Y - 2, X + 3, Y + 3);
  end;
  { Where something that is dragged goes to }
  if (FTarget = Index) and (FTarget <> FDragged) then
  begin
    Canvas.Pen.Color := clHighlight;
    Canvas.Brush.Style := bsClear;
    Canvas.Rectangle(R.Left, R.Top, R.Right, R.Bottom);
  end;
end;

end.
