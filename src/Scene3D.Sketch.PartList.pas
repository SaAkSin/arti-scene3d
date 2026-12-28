{ A list of the components of a model, or of those in a folder of files, with a small picture of
  each. A click lets one hang at the mouse, to be put into the drawing with the next click. }
unit Scene3D.Sketch.PartList;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, StrUtils, Generics.Collections, Generics.Defaults,
  System.UITypes, Vcl.Backend, Vcl.Graphics, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls,
  Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Storage, Scene3D.Sketch.Import,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Modeler;

type
  { The components of the model, or the files in Folder }
  TPartSource = (psModel, psFolder);

  TPartRow = record
    Name: string;
    { The number of the part, or -1 for a file }
    Part: Integer;
    FileName: string;
    { The folder in Folder that the file is in }
    Group: string;
    { Of what is in the model: how often it is there, and what one sees of it }
    Number, Edges, Faces: Integer;
  end;

  { Reads a file that this unit does not know into an empty model. Raises ESketchError when that
    does not work. }
  TReadPartEvent = procedure(Sender: TObject; const FileName: string; Model: TSketchModel) of
    object;

  { The program calls UpdateParts when the model has changed. }
  TSketchPartList = class(TCustomListBox)
  private type
    TPicture = record
      { What it was made of }
      Mark: Int64;
      { Nil when it cannot be drawn }
      Bitmap: TBitmap;
    end;
    { A file that was read. The clip then has the numbers of the model that it was put into. }
    TReadFile = record
      Age: Int64;
      Clip: TSketchClip;
    end;
    { How much is in a part without those inside, and with them }
    TCounted = record
      Version: Integer;
      Edges, Faces, AllEdges, AllFaces: Integer;
      Done: Boolean;
    end;
  private
    FCounted: TArray<TCounted>;
    FEditor: TSketchEditor;
    FModeler: TSketchModeler;
    FRows: TArray<TPartRow>;
    FSource: TPartSource;
    FFolder: string;
    FExtensions: string;
    FSearch: string;
    { What is in the folder, from the last time that it was read }
    FFiles: TArray<TPartRow>;
    FHasFiles: Boolean;
    FChange, FDocument: Integer;
    FHasRows: Boolean;
    { By the number of the part, or by the name of the file }
    FPictures: TDictionary<string, TPicture>;
    FRead: TDictionary<string, TReadFile>;
    FTimer: TTimer;
    FOnReadFile: TReadPartEvent;
    procedure DropPictures;
    function FillModel: TArray<TPartRow>;
    function FillFolder: TArray<TPartRow>;
    procedure ReadFolder(const Path, Group: string; Depth: Integer);
    function GetChosenFile: string;
    function GetChosenPart: Integer;
    function GetRow(Row: Integer): TPartRow;
    function KeyOf(const Row: TPartRow): string;
    function MarkOf(const Row: TPartRow): Int64;
    function ReadClip(const FileName: string): TSketchClip;
    procedure SetFolder(const Value: string);
    procedure SetModeler(Value: TSketchModeler);
    procedure SetSearch(const Value: string);
    procedure SetSource(Value: TPartSource);
    procedure TimerTick(Sender: TObject);
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { What is chosen stays so, also when it has another row now. }
    procedure UpdateParts;
    { Reads the folder again }
    procedure UpdateFolder;
    { Draws one of the pictures that are seen and not there yet. False when there is none. It is
      done by itself, one after the other. }
    function DrawNext: Boolean;
    { Lets the chosen one hang at the mouse until the next click. A file that cannot be read
      raises ESketchError. False without a chosen one, and when it would be in itself. }
    function PlaceChosen: Boolean;
    { Selects all of it that are in what is open }
    procedure SelectChosen;
    { Puts it in the place of all selected groups and components, and tells how many there
      were }
    function ReplaceChosen: Integer;
    procedure NameChosen(const Name: string);
    { Writes the chosen component of the model into a file of its own }
    procedure SaveChosen(const FileName: string);
    procedure ChoosePart(Part: Integer);
    procedure ChooseFile(const FileName: string);
    { -1 for a file, or when nothing is chosen }
    property ChosenPart: Integer read GetChosenPart;
    { Empty for a component of the model }
    property ChosenFile: string read GetChosenFile;
    property Rows[Row: Integer]: TPartRow read GetRow;
    { Shows only what has this in its name }
    property Search: string read FSearch write SetSearch;
    { For programs without a TSketchModeler }
    property Editor: TSketchEditor read FEditor write FEditor;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    property Source: TPartSource read FSource write SetSource default psModel;
    { Folders in it count, too. }
    property Folder: string read FFolder write SetFolder;
    { Of the files that count, such as .ask;.obj. Without OnReadFile only .ask and the kinds
      that Scene3D.Sketch.Import knows can be read. }
    property Extensions: string read FExtensions write FExtensions;
    property Align;
    property Anchors;
    property BorderStyle;
    property Color default clWindow;
    property Enabled;
    property Font;
    property ItemHeight default 44;
    property ParentColor default False;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
    property OnReadFile: TReadPartEvent read FOnReadFile write FOnReadFile;
  end;

{ A part of a model as something that was copied, to be put in again }
function PartClip(Model: TSketchModel; Part: Integer): TSketchClip;
{ Writes what is in a part as a model of its own. Raises ESketchError. }
procedure SavePart(Model: TSketchModel; Part: Integer; const FileName: string);
{ The component of the model that is the same as the only one in a clip, or -1. A file that is
  put in twice then is one component. }
function FindPart(Model: TSketchModel; const Clip: TSketchClip): Integer;

implementation

const
  UsualExtensions = '.ask';
  { The picture is as wide as high, with a frame around it. }
  PictureGap = 3;
  { More takes too long only for a small picture. }
  MaxFaces = 60000;
  MaxFiles = 5000;
  MaxDepth = 6;

function PartClip(Model: TSketchModel; Part: Integer): TSketchClip;
var
  I: Integer;
begin
  Result := Default(TSketchClip);
  SetLength(Result.Content.Places, 1);
  Result.Content.Places[0].Part := Part;
  Result.Content.Places[0].Place := NoPlace3;
  SetLength(Result.Parts, Model.NumParts);
  for I := 0 to High(Result.Parts) do
    Result.Parts[I] := Model.Parts[I];
  Result.Materials := Model.AllMaterials;
  SetLength(Result.Tags, Model.NumTags);
  for I := 0 to High(Result.Tags) do
  begin
    Result.Tags[I] := Model.Tags[I + 1];
    Result.Tags[I].Hidden := Model.IsOff(I + 1);
    Result.Tags[I].Folder := 0;
  end;
  Result.Document := Model.Document;
  Result.Filled := True;
end;

{ An empty model gets nothing but the clip. }
procedure FillWith(Model: TSketchModel; Clip: TSketchClip);
begin
  Model.BeginChange;
  if Model.AdoptClip(Clip) then Model.PutClip(Clip, Vector3(0, 0, 0));
  Model.EndChange;
end;

procedure SavePart(Model: TSketchModel; Part: Integer; const FileName: string);
var
  Alone: TSketchModel;
  State: TSketchState;
  Parts, Materials, Tags: Integer;
begin
  Alone := TSketchModel.Create;
  try
    FillWith(Alone, PartClip(Model, Part));
    { What is open is what the state begins with. }
    if not Alone.OpenPart(0) then
      raise ESketchError.Create('이 컴포넌트는 저장할 수 없습니다.');
    State := Alone.Copy;
    State.Open := nil;
    Alone.Assign(State);
    Alone.BeginChange;
    Alone.Purge(Parts, Materials, Tags);
    Alone.EndChange;
    Alone.Units := Model.Units;
    Alone.NoFigure := True;
    SaveSketch(Alone, FileName);
  finally
    Alone.Free;
  end;
end;

function SameParts(const A: TSketchPart; const PartsA: TSketchParts; const B: TSketchPart;
  Model: TSketchModel): Boolean;
var
  I: Integer;
begin
  Result := (A.IsGroup = B.IsGroup) and (Length(A.Content.Points) = Length(B.Content.Points)) and
    (Length(A.Content.Edges) = Length(B.Content.Edges)) and
    (Length(A.Content.Faces) = Length(B.Content.Faces)) and
    (Length(A.Content.Places) = Length(B.Content.Places));
  if not Result then Exit;
  if (A.Content.Points <> nil) and not CompareMem(@A.Content.Points[0], @B.Content.Points[0],
    Length(A.Content.Points) * SizeOf(TVector3)) then Exit(False);
  for I := 0 to High(A.Content.Places) do
  begin
    if not CompareMem(@A.Content.Places[I].Place, @B.Content.Places[I].Place,
      SizeOf(TPlace3)) then Exit(False);
    if not SameParts(PartsA[A.Content.Places[I].Part], PartsA,
      Model.Parts[B.Content.Places[I].Part], Model) then Exit(False);
  end;
end;

function FindPart(Model: TSketchModel; const Clip: TSketchClip): Integer;
var
  Part: TSketchPart;
begin
  if (Length(Clip.Content.Places) = 1) and (Clip.Content.Points = nil) then
  begin
    Part := Clip.Parts[Clip.Content.Places[0].Part];
    for Result := 0 to Model.NumParts - 1 do
      if (Model.Parts[Result].Name = Part.Name) and not Part.IsGroup and
        SameParts(Part, Clip.Parts, Model.Parts[Result], Model) then Exit;
  end;
  Result := -1;
end;

function CompareRows(const A, B: TPartRow): Integer;
begin
  Result := AnsiCompareText(A.Group, B.Group);
  if Result = 0 then Result := AnsiCompareText(A.Name, B.Name);
  if Result = 0 then Result := A.Part - B.Part;
end;

procedure SortRows(var Rows: TArray<TPartRow>);
begin
  TArrayHelper<TPartRow>.Sort(Rows, TComparer<TPartRow>.Construct(CompareRows));
end;

{ TSketchPartList }

constructor TSketchPartList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ItemHeight := 44;
  AlwaysHighlight := True;
  FExtensions := UsualExtensions;
  FPictures := TDictionary<string, TPicture>.Create;
  FRead := TDictionary<string, TReadFile>.Create;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 20;
  FTimer.OnTimer := TimerTick;
end;

destructor TSketchPartList.Destroy;
begin
  FEditor := nil;
  if FPictures <> nil then DropPictures;
  FPictures.Free;
  FRead.Free;
  inherited Destroy;
end;

procedure TSketchPartList.DropPictures;
var
  Picture: TPicture;
begin
  for Picture in FPictures.Values do
    Picture.Bitmap.Free;
  FPictures.Clear;
end;

procedure TSketchPartList.SetModeler(Value: TSketchModeler);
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
  UpdateParts;
end;

procedure TSketchPartList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then
  begin
    FModeler := nil;
    FEditor := nil;
  end;
end;

function TSketchPartList.GetRow(Row: Integer): TPartRow;
begin
  Result := FRows[Row];
end;

function TSketchPartList.GetChosenPart: Integer;
begin
  Result := -1;
  if InRange(ItemIndex, 0, High(FRows)) then Result := FRows[ItemIndex].Part;
end;

function TSketchPartList.GetChosenFile: string;
begin
  Result := '';
  if InRange(ItemIndex, 0, High(FRows)) then Result := FRows[ItemIndex].FileName;
end;

procedure TSketchPartList.ChoosePart(Part: Integer);
var
  I: Integer;
begin
  ItemIndex := -1;
  for I := 0 to High(FRows) do
    if (FRows[I].Part = Part) and (Part >= 0) then ItemIndex := I;
  if ItemIndex >= 0 then MakeVisible(ItemIndex);
end;

procedure TSketchPartList.ChooseFile(const FileName: string);
var
  I: Integer;
begin
  ItemIndex := -1;
  for I := 0 to High(FRows) do
    if (FileName <> '') and SameFileName(FRows[I].FileName, FileName) then ItemIndex := I;
  if ItemIndex >= 0 then MakeVisible(ItemIndex);
end;

procedure TSketchPartList.SetSource(Value: TPartSource);
begin
  if Value = FSource then Exit;
  FSource := Value;
  FHasRows := False;
  FHasFiles := False;
  ItemIndex := -1;
  UpdateParts;
end;

procedure TSketchPartList.SetFolder(const Value: string);
begin
  if Value = FFolder then Exit;
  FFolder := Value;
  UpdateFolder;
end;

procedure TSketchPartList.SetSearch(const Value: string);
begin
  if Value = FSearch then Exit;
  FSearch := Value;
  FHasRows := False;
  UpdateParts;
end;

procedure TSketchPartList.UpdateFolder;
begin
  FHasFiles := False;
  FHasRows := False;
  UpdateParts;
end;

function TSketchPartList.FillModel: TArray<TPartRow>;
var
  Model: TSketchModel;
  Numbers: TArray<Integer>;
  I, N: Integer;

  procedure Count(const Places: TSketchPlaces);
  var
    I: Integer;
  begin
    for I := 0 to High(Places) do
      if not Places[I].Dead then Inc(Numbers[Places[I].Part]);
  end;

  { Every part is counted only once, however often it is placed. }
  procedure CountInside(Part: Integer);
  var
    Content: TSketchContent;
    I, Edges, Faces: Integer;
  begin
    if FCounted[Part].Done then Exit;
    FCounted[Part].Done := True;
    Content := Model.Parts[Part].Content;
    if FCounted[Part].Version <> Model.Parts[Part].Version then
    begin
      FCounted[Part].Version := Model.Parts[Part].Version;
      FCounted[Part].Edges := 0;
      FCounted[Part].Faces := 0;
      for I := 0 to High(Content.Edges) do
        if not Content.Edges[I].Dead then Inc(FCounted[Part].Edges);
      for I := 0 to High(Content.Faces) do
        if not Content.Faces[I].Dead then Inc(FCounted[Part].Faces);
    end;
    Edges := FCounted[Part].Edges;
    Faces := FCounted[Part].Faces;
    for I := 0 to High(Content.Places) do
    begin
      if Content.Places[I].Dead then Continue;
      CountInside(Content.Places[I].Part);
      Inc(Edges, FCounted[Content.Places[I].Part].AllEdges);
      Inc(Faces, FCounted[Content.Places[I].Part].AllFaces);
    end;
    FCounted[Part].AllEdges := Edges;
    FCounted[Part].AllFaces := Faces;
  end;

begin
  Result := nil;
  Model := FEditor.Model;
  Numbers := nil;
  SetLength(Numbers, Model.NumParts);
  { What a part has inside counts once, also when the part itself is not used. }
  if Model.NumOpen > 0 then
    Count(Model.OpenPartAt(0).Outer.Places)
  else
    Count(Model.Content.Places);
  for I := 0 to Model.NumParts - 1 do
    Count(Model.Parts[I].Content.Places);
  SetLength(FCounted, Model.NumParts);
  for I := 0 to High(FCounted) do
    FCounted[I].Done := False;
  SetLength(Result, Model.NumParts);
  N := 0;
  for I := 0 to Model.NumParts - 1 do
  begin
    if Model.Parts[I].IsGroup then Continue;
    Result[N] := Default(TPartRow);
    Result[N].Part := I;
    Result[N].Name := Model.Parts[I].Name;
    Result[N].Number := Numbers[I];
    CountInside(I);
    Result[N].Edges := FCounted[I].AllEdges;
    Result[N].Faces := FCounted[I].AllFaces;
    Inc(N);
  end;
  SetLength(Result, N);
end;

procedure TSketchPartList.ReadFolder(const Path, Group: string; Depth: Integer);
var
  Found: TSearchRec;
  Row: TPartRow;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, Found) <> 0 then Exit;
  try
    repeat
      if (Found.Name = '') or (Found.Name[1] = '.') or (Length(FFiles) >= MaxFiles) then
        Continue;
      if Found.Attr and faDirectory <> 0 then
      begin
        if Depth < MaxDepth then
          ReadFolder(IncludeTrailingPathDelimiter(Path) + Found.Name,
            Group + IfThen(Group <> '', ' / ') + Found.Name, Depth + 1);
        Continue;
      end;
      if not MatchText(ExtractFileExt(Found.Name), SplitString(FExtensions, ';')) then Continue;
      Row := Default(TPartRow);
      Row.Part := -1;
      Row.Name := ChangeFileExt(Found.Name, '');
      Row.FileName := IncludeTrailingPathDelimiter(Path) + Found.Name;
      Row.Group := Group;
      FFiles := FFiles + [Row];
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

function TSketchPartList.FillFolder: TArray<TPartRow>;
begin
  if not FHasFiles then
  begin
    FFiles := nil;
    if FFolder <> '' then ReadFolder(FFolder, '', 0);
    FHasFiles := True;
  end;
  Result := System.Copy(FFiles);
end;

procedure TSketchPartList.UpdateParts;
var
  Old: string;
  Wanted: string;
  All: TArray<TPartRow>;
  I, Top, Chosen: Integer;
begin
  { While a component hangs at the mouse, too }
  if (FEditor <> nil) and FEditor.Model.Changing then Exit;
  if (FEditor <> nil) and (FEditor.Model.Document <> FDocument) then
  begin
    FDocument := FEditor.Model.Document;
    if FSource = psModel then DropPictures;
    FHasRows := False;
    if FSource = psModel then ItemIndex := -1;
  end;
  if (FEditor <> nil) and (FSource = psModel) and (FEditor.Model.Changes <> FChange) then
    FHasRows := False;
  if FHasRows then Exit;
  Old := '';
  if InRange(ItemIndex, 0, High(FRows)) then Old := KeyOf(FRows[ItemIndex]);
  Top := TopIndex;
  All := nil;
  if FSource = psFolder then
    All := FillFolder
  else if FEditor <> nil then
  begin
    FChange := FEditor.Model.Changes;
    All := FillModel;
  end;
  Wanted := AnsiLowerCase(Trim(FSearch));
  FRows := nil;
  for I := 0 to High(All) do
    if (Wanted = '') or (Pos(Wanted, AnsiLowerCase(All[I].Group + ' ' + All[I].Name)) > 0) then
      FRows := FRows + [All[I]];
  SortRows(FRows);
  FHasRows := True;
  Chosen := -1;
  Items.BeginUpdate;
  try
    Items.Clear;
    for I := 0 to High(FRows) do
    begin
      Items.Add(FRows[I].Name);
      if KeyOf(FRows[I]) = Old then Chosen := I;
    end;
  finally
    Items.EndUpdate;
  end;
  ItemIndex := Chosen;
  TopIndex := Top;
  Invalidate;
end;

{ The pictures }

function TSketchPartList.KeyOf(const Row: TPartRow): string;
begin
  if Row.Part >= 0 then
    Result := IntToStr(Row.Part)
  else
    Result := Row.FileName;
end;

{ Another number when the picture is not right any more }
function TSketchPartList.MarkOf(const Row: TPartRow): Int64;
var
  Model: TSketchModel;
  Done: TArray<Boolean>;
  I: Integer;

  procedure Add(Value: Int64);
  begin
    {$push}{$Q-}{$R-}
    Result := Result * 1000003 xor Value;
    {$pop}
  end;

  procedure AddPart(Part: Integer);
  var
    I: Integer;
    Places: TSketchPlaces;
  begin
    if Done[Part] then Exit;
    Done[Part] := True;
    Add(Model.Parts[Part].Version);
    Places := Model.Parts[Part].Content.Places;
    for I := 0 to High(Places) do
      if not Places[I].Dead then AddPart(Places[I].Part);
  end;

begin
  Result := 1;
  if Row.Part < 0 then
  begin
    Result := FileAge(Row.FileName);
    Exit;
  end;
  Model := FEditor.Model;
  Done := nil;
  SetLength(Done, Model.NumParts);
  AddPart(Row.Part);
  for I := 1 to Model.NumMaterials do
    with Model.Materials[I] do
    begin
      Add(Color);
      Add(Round(Opacity * 1000));
      Add(Length(Image));
    end;
end;

function TSketchPartList.ReadClip(const FileName: string): TSketchClip;
var
  Known: TReadFile;
  Model, Whole: TSketchModel;
  State: TSketchState;
  Age: Int64;
  Name: string;
begin
  Age := FileAge(FileName);
  if FRead.TryGetValue(FileName, Known) and (Known.Age = Age) then Exit(Known.Clip);
  Model := TSketchModel.Create;
  Whole := TSketchModel.Create;
  try
    if SameText(ExtractFileExt(FileName), '.ask') then
    begin
      LoadSketch(Whole, FileName);
      State := Whole.Whole;
    end
    else if IsModelFile(FileName) then
      State := ReadModel(FileName, DefaultImport)
    else if Assigned(FOnReadFile) then
    begin
      FOnReadFile(Self, FileName, Whole);
      State := Whole.Whole;
    end
    else
      raise ESketchError.CreateFmt('%s 파일은 읽을 수 없는 형식입니다.', [FileName]);
    Name := ChangeFileExt(ExtractFileName(FileName), '');
    Model.BeginChange;
    Model.AddModel(Name, State);
    Model.EndChange;
    Model.SelectAll;
    Known.Clip := Model.TakeSelected;
    if not Known.Clip.Filled then
      raise ESketchError.CreateFmt('%s 파일에는 넣을 것이 없습니다.', [FileName]);
    Known.Age := Age;
  finally
    Model.Free;
    Whole.Free;
  end;
  FRead.AddOrSetValue(FileName, Known);
  Result := Known.Clip;
end;

function TSketchPartList.DrawNext: Boolean;
var
  I, J, Side, Faces, MoreEdges, MoreFaces: Integer;
  Picture, Old: TPicture;
  Model: TSketchModel;
  Clip: TSketchClip;
begin
  Result := False;
  if (FEditor = nil) or FEditor.Model.Changing or not FHasRows then Exit;
  for I := TopIndex to Min(TopIndex + VisibleRows, High(FRows)) do
  begin
    Picture := Default(TPicture);
    Picture.Mark := MarkOf(FRows[I]);
    if FPictures.TryGetValue(KeyOf(FRows[I]), Old) then
    begin
      if Old.Mark = Picture.Mark then Continue;
      Old.Bitmap.Free;
      FPictures.Remove(KeyOf(FRows[I]));
    end;
    Result := True;
    { Also when it does not work, so that it is not tried again }
    FPictures.Add(KeyOf(FRows[I]), Picture);
    if FRows[I].Faces > MaxFaces then Exit;
    Model := TSketchModel.Create;
    try
      try
        if FRows[I].Part >= 0 then
          Clip := PartClip(FEditor.Model, FRows[I].Part)
        else
          Clip := ReadClip(FRows[I].FileName);
        FillWith(Model, Clip);
        Faces := Model.NumFaces;
        for J := 0 to Model.NumPlaces - 1 do
        begin
          Model.CountPart(Model.Places[J].Part, MoreEdges, MoreFaces);
          Inc(Faces, MoreFaces);
        end;
        if Faces > MaxFaces then Exit;
        Picture.Bitmap := TBitmap.Create;
        { Twice as large as on the screen, for those with many pixels }
        Side := (ItemHeight - 2 * PictureGap) * 2;
        if not FEditor.TakeSample(Model, Picture.Bitmap, Side, Side) then
          FreeAndNil(Picture.Bitmap);
        FPictures.AddOrSetValue(KeyOf(FRows[I]), Picture);
      except
        { The user is told when it is put into the drawing. }
        on ESketchError do;
      end;
    finally
      Model.Free;
    end;
    Invalidate;
    Exit;
  end;
end;

procedure TSketchPartList.TimerTick(Sender: TObject);
begin
  if not DrawNext then FTimer.Enabled := False;
end;

{ What can be done with the chosen one }

function TSketchPartList.PlaceChosen: Boolean;
var
  Clip: TSketchClip;
  Known: TReadFile;
  Name: string;
  Part: Integer;
begin
  Result := False;
  if (FEditor = nil) or not InRange(ItemIndex, 0, High(FRows)) then Exit;
  { Another one can still hang at the mouse. }
  FEditor.Cancel;
  Part := ChosenPart;
  Name := ChosenFile;
  if Part < 0 then
  begin
    Clip := ReadClip(Name);
    if Clip.Document <> FEditor.Model.Document then Part := FindPart(FEditor.Model, Clip);
  end;
  if Part >= 0 then
  begin
    { With the direction and size that it has in the file }
    if Name <> '' then
    begin
      Known.Clip := Clip;
      Clip := PartClip(FEditor.Model, Part);
      Clip.Content.Places[0].Place := Known.Clip.Content.Places[0].Place;
      Clip.Spot := Known.Clip.Spot;
    end
    else
      Clip := PartClip(FEditor.Model, Part);
    Exit(FEditor.PlaceClip(Clip));
  end;
  Result := FEditor.PlaceClip(Clip);
end;

procedure TSketchPartList.SelectChosen;
begin
  if ChosenPart >= 0 then FEditor.SelectPlacesOf(ChosenPart);
end;

function TSketchPartList.ReplaceChosen: Integer;
var
  Clip: TSketchClip;
  Part: Integer;
begin
  Result := 0;
  if (FEditor = nil) or not InRange(ItemIndex, 0, High(FRows)) or
    not FEditor.HasPlaceSelected then Exit;
  if ChosenPart >= 0 then Exit(FEditor.ReplaceSelected(ChosenPart));
  Clip := ReadClip(ChosenFile);
  if (Length(Clip.Content.Places) <> 1) or (Clip.Content.Points <> nil) then Exit;
  Part := -1;
  if Clip.Document <> FEditor.Model.Document then Part := FindPart(FEditor.Model, Clip);
  if Part >= 0 then Exit(FEditor.ReplaceSelected(Part));
  FEditor.BeginStep;
  { All that it needs comes in the same step. }
  if FEditor.Model.AdoptClip(Clip) then
    Result := FEditor.Model.ReplaceSelected(Clip.Content.Places[0].Part);
  if Result > 0 then FEditor.EndStep else FEditor.Cancel;
end;

procedure TSketchPartList.NameChosen(const Name: string);
begin
  if ChosenPart >= 0 then FEditor.NamePart(ChosenPart, Name);
  UpdateParts;
end;

procedure TSketchPartList.SaveChosen(const FileName: string);
begin
  if ChosenPart < 0 then Exit;
  FEditor.Cancel;
  SavePart(FEditor.Model, ChosenPart, FileName);
  FHasFiles := False;
end;

{ The mouse and the keyboard }

procedure TSketchPartList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = vkReturn) and (ItemIndex >= 0) then
  begin
    PlaceChosen;
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TSketchPartList.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button = mbLeft) and (ItemIndex >= 0) and
    (ItemAtPos(Point(X, Y), True) = ItemIndex) then PlaceChosen;
end;

procedure TSketchPartList.PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean);
var
  Row, Box: TRect;
  Picture: TPicture;
  Text: string;
  I: Integer;
begin
  if Index > High(FRows) then Exit;
  Box := Rect(R.Left + PictureGap, R.Top + PictureGap, R.Left + ItemHeight - PictureGap,
    R.Bottom - PictureGap);
  Row := Rect(Box.Right + 2, R.Top + 4, R.Right - 2, (R.Top + R.Bottom) div 2 + 1);
  Canvas.Brush.Style := bsClear;
  Canvas.TextRect(Row, Row.Left + 4, Row.Top + 1, FRows[Index].Name);
  if FRows[Index].Part < 0 then
    Text := FRows[Index].Group
  else if FRows[Index].Number = 0 then
    Text := Format('쓰지 않음, 면 %d', [FRows[Index].Faces])
  else
    Text := Format('%d개, 모서리 %d, 면 %d', [FRows[Index].Number, FRows[Index].Edges,
      FRows[Index].Faces]);
  if not IsSelected then Canvas.Font.Color := clGrayText;
  Row := Rect(Row.Left, (R.Top + R.Bottom) div 2 + 1, Row.Right, R.Bottom - 2);
  Canvas.TextRect(Row, Row.Left + 4, Row.Top + 1, Text);
  Canvas.Pen.Color := clBtnShadow;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clWhite;
  Canvas.Rectangle(Box.Left, Box.Top, Box.Right, Box.Bottom);
  if FPictures.TryGetValue(KeyOf(FRows[Index]), Picture) and (Picture.Bitmap <> nil) then
    Canvas.StretchDraw(Rect(Box.Left + 1, Box.Top + 1, Box.Right - 1, Box.Bottom - 1),
      Picture.Bitmap)
  else
  begin
    { The mark of a component }
    Canvas.Brush.Color := clBtnShadow;
    for I := 0 to 3 do
      Canvas.FillRect(Bounds((Box.Left + Box.Right) div 2 - 8 + I mod 2 * 9,
        (Box.Top + Box.Bottom) div 2 - 8 + I div 2 * 9, 7, 7));
  end;
  { A picture cannot be made while another one is painted. }
  FTimer.Enabled := FTimer.Enabled or (FEditor <> nil) and
    (not FPictures.ContainsKey(KeyOf(FRows[Index])) or (Picture.Mark <> MarkOf(FRows[Index])));
end;

end.
