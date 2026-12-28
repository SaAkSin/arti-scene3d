{ Lists what a model is made of, such as how many of each component there are and how large they
  are, as a table and as a file for a spreadsheet. }
unit Scene3D.Sketch.Report;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, fpjson, jsonparser, Scene3D.Geometry, Scene3D.Sketch.Look,
  Scene3D.Sketch.Model, Scene3D.Sketch.Solid, Scene3D.Sketch.Units, Scene3D.Sketch.Modeler;

type
  { What one can know about a group or a component where it is placed: its name and that of its
    component, its place in what it is in, how large the component is along its own axes, how
    deep it is in the model, and the names of all that it is in. The model itself is on the
    level 1. }
  TReportField = (rfComponent, rfQuantity, rfName, rfTag, rfMaterial, rfVolume, rfX, rfY, rfZ,
    rfLengthX, rfLengthY, rfLengthZ, rfLevel, rfPath);
  { What stands in a row for several of them: every value once, the same with how often it is
    there, every value times how often it is there, or all of them together. The last two are for
    numbers. }
  TReportSum = (rsValues, rsCounts, rsSubtotals, rsTotal);

  TReportColumn = record
    Field: TReportField;
    { Empty for the usual title }
    Title: string;
    Sum: TReportSum;
    { There is one row for all that have the same in all of these columns. They come first,
      and the rows are sorted by them. }
    Groups: Boolean;
  end;
  TReportColumns = array of TReportColumn;

  TReportStyle = record
    Name: string;
    { Of what is selected, else of the whole model }
    OnlySelected: Boolean;
    { Such as 1-3, 5. Empty for all. }
    Levels: string;
    Columns: TReportColumns;
    { With OwnUnits lengths are written with these, and else as in the model. }
    OwnUnits: Boolean;
    Units: TSketchUnits;
  end;

  TReportTable = record
    Titles: array of string;
    Rows: array of array of string;
  end;

  { Without a Modeler the report is empty. }
  TSketchReport = class(TComponent)
  private
    FModeler: TSketchModeler;
    FStyle: TReportStyle;
    procedure SetModeler(Value: TSketchModeler);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    function Table: TReportTable;
    { For spreadsheets: UTF-8 with commas. Raises ESketchError when that is not possible. }
    procedure SaveToFile(const FileName: string);
    property Style: TReportStyle read FStyle write FStyle;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
  end;

const
  NumberFields = [rfQuantity, rfVolume, rfX, rfY, rfZ, rfLengthX, rfLengthY, rfLengthZ, rfLevel];

{ How many of each component there are }
function DefaultReport: TReportStyle;
function ReportTitle(Field: TReportField): string;
function MakeReport(Model: TSketchModel; const Style: TReportStyle): TReportTable;
function ReportAsCsv(const Table: TReportTable): string;
{ For keeping it in a file. The second one raises ESketchError. }
function ReportStyleToText(const Style: TReportStyle): string;
function TextToReportStyle(const Text: string): TReportStyle;
{ Whether a level is one of those in a text such as 1-3, 5 }
function HasLevel(const Levels: string; Level: Integer): Boolean;

implementation

const
  Titles: array[TReportField] of string = ('컴포넌트', '수량', '이름', '태그', '재질', '부피', 'X',
    'Y', 'Z', '길이 X', '길이 Y', '길이 Z', '단계', '경로');
  FieldNames: array[TReportField] of string = ('component', 'quantity', 'name', 'tag',
    'material', 'volume', 'x', 'y', 'z', 'length x', 'length y', 'length z', 'level', 'path');
  SumNames: array[TReportSum] of string = ('values', 'counts', 'subtotals', 'total');
  FormatNames: array[TUnitFormat] of string = ('decimal', 'architectural', 'engineering',
    'fractional');
  UnitNames: array[TLengthUnit] of string = ('mm', 'cm', 'm', 'in', 'ft');

type
  { Text or a number for each field }
  TReportEntry = record
    Texts: array[TReportField] of string;
    Numbers: array[TReportField] of Double;
  end;

function DefaultReport: TReportStyle;

  procedure Add(Field: TReportField; Groups: Boolean = False; Sum: TReportSum = rsValues);
  begin
    SetLength(Result.Columns, Length(Result.Columns) + 1);
    Result.Columns[High(Result.Columns)].Field := Field;
    Result.Columns[High(Result.Columns)].Groups := Groups;
    Result.Columns[High(Result.Columns)].Sum := Sum;
  end;

begin
  Result := Default(TReportStyle);
  Result.Name := '컴포넌트 수량';
  Result.Units := Millimeters;
  Add(rfComponent, True);
  Add(rfQuantity, False, rsTotal);
  Add(rfName);
  Add(rfTag);
  Add(rfMaterial);
  Add(rfLengthX);
  Add(rfLengthY);
  Add(rfLengthZ);
  Add(rfVolume);
end;

function ReportTitle(Field: TReportField): string;
begin
  Result := Titles[Field];
end;

function HasLevel(const Levels: string; Level: Integer): Boolean;
var
  Part: string;
  Dash, First, Last: Integer;
begin
  if Trim(Levels) = '' then Exit(True);
  Result := False;
  for Part in Levels.Split([',']) do
  begin
    Dash := Pos('-', Part);
    if Dash = 0 then
    begin
      First := StrToIntDef(Trim(Part), 0);
      Last := First;
    end
    else
    begin
      First := StrToIntDef(Trim(Copy(Part, 1, Dash - 1)), 1);
      Last := StrToIntDef(Trim(Copy(Part, Dash + 1, MaxInt)), MaxInt);
    end;
    if (First > 0) and (Level >= First) and (Level <= Last) then Exit(True);
  end;
end;

{ Reading the model }

function MakeReport(Model: TSketchModel; const Style: TReportStyle): TReportTable;
type
  TKnownPart = record
    Known: Boolean;
    Box: TBox3;
    Volume: Double;
  end;
var
  State: TSketchState;
  Entries: array of TReportEntry;
  Count: Integer;
  Parts: array of TKnownPart;
  Units: TSketchUnits;
  Columns: TReportColumns;
  Order, Starts: array of Integer;

  procedure Learn(Part: Integer);
  var
    I: Integer;

    procedure Include(const Content: TSketchContent; const World: TPlace3);
    var
      I: Integer;
    begin
      for I := 0 to High(Content.Points) do
        Parts[Part].Box.Include(PlacePoint(World, Content.Points[I]));
      for I := 0 to High(Content.Places) do
        if not Content.Places[I].Dead then
          Include(State.Parts[Content.Places[I].Part].Content,
            PlaceInside(World, Content.Places[I].Place));
    end;

  begin
    if Parts[Part].Known then Exit;
    Parts[Part].Known := True;
    Parts[Part].Box.Clear;
    Include(State.Parts[Part].Content, NoPlace3);
    Parts[Part].Volume := 0;
    { Something else inside makes no body of it. }
    for I := 0 to High(State.Parts[Part].Content.Places) do
      if not State.Parts[Part].Content.Places[I].Dead then Exit;
    Parts[Part].Volume := SolidVolume(State.Parts[Part].Content);
  end;

  function NewEntry(Level: Integer; const Name, Path: string): Integer;
  begin
    if Count = Length(Entries) then SetLength(Entries, Count * 2 + 16);
    Result := Count;
    Inc(Count);
    Entries[Result] := Default(TReportEntry);
    with Entries[Result] do
    begin
      Texts[rfName] := Name;
      Texts[rfPath] := Path;
      Numbers[rfQuantity] := 1;
      Numbers[rfLevel] := Level;
    end;
  end;

  { Size is how much larger the space around it is than in its part. }
  procedure Walk(const Places: TSketchPlaces; const Back: TPlace3; Level: Integer;
    const Path: string; Size: Double; Chosen: Boolean);
  var
    I, N: Integer;
    Name: string;
    Where: TVector3;
  begin
    for I := 0 to High(Places) do
      with Places[I] do
      begin
        if Dead or not (Chosen or Selected) then Continue;
        Name := Places[I].Name;
        if Name = '' then Name := State.Parts[Part].Name;
        if Name = '' then
          if State.Parts[Part].IsGroup then Name := '그룹' else Name := '컴포넌트';
        if HasLevel(Style.Levels, Level) then
        begin
          Learn(Part);
          N := NewEntry(Level, Name, Path + Name);
          if not State.Parts[Part].IsGroup then
            Entries[N].Texts[rfComponent] := State.Parts[Part].Name;
          Entries[N].Texts[rfTag] := '태그 없음';
          if (Tag > 0) and (Tag <= Length(State.Tags)) then
            Entries[N].Texts[rfTag] := State.Tags[Tag - 1].Name;
          if (Paint > 0) and (Paint <= Length(State.Materials)) then
            Entries[N].Texts[rfMaterial] := State.Materials[Paint - 1].Name;
          Entries[N].Numbers[rfVolume] := Parts[Part].Volume * Abs(Size * PlaceSize(Place));
          Where := PlacePoint(Back, Place.Origin);
          Entries[N].Numbers[rfX] := Where.X;
          Entries[N].Numbers[rfY] := Where.Y;
          Entries[N].Numbers[rfZ] := Where.Z;
          if Parts[Part].Box.Filled then
          begin
            Where := Sub3(Parts[Part].Box.Max, Parts[Part].Box.Min);
            Entries[N].Numbers[rfLengthX] := Where.X;
            Entries[N].Numbers[rfLengthY] := Where.Y;
            Entries[N].Numbers[rfLengthZ] := Where.Z;
          end;
        end;
        Walk(State.Parts[Part].Content.Places, NoPlace3, Level + 1, Path + Name + '/',
          Size * PlaceSize(Place), True);
      end;
  end;

  function NumberOf(Field: TReportField; Value: Double): string;
  begin
    case Field of
      rfQuantity, rfLevel: Result := IntToStr(Round(Value));
      { No body has none. }
      rfVolume: if Value <= 0 then Result := '' else Result := VolumeText(Value, Units);
    else
      Result := PlainLengthText(Value, Units);
    end;
  end;

  function TextOf(Entry: Integer; Field: TReportField): string;
  begin
    if Field in NumberFields then
      Result := NumberOf(Field, Entries[Entry].Numbers[Field])
    else
      Result := Entries[Entry].Texts[Field];
  end;

  { Below zero when A comes first }
  function Compare(A, B: Integer; Field: TReportField): Integer;
  begin
    if Field in NumberFields then
      Result := CompareValue(Entries[A].Numbers[Field], Entries[B].Numbers[Field])
    else
      Result := AnsiCompareText(Entries[A].Texts[Field], Entries[B].Texts[Field]);
    { Numbers that look the same are the same. }
    if TextOf(A, Field) = TextOf(B, Field) then Result := 0;
  end;

  function CompareRows(A, B: Integer): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to High(Columns) do
      if Columns[I].Groups and (Result = 0) then Result := Compare(A, B, Columns[I].Field);
  end;

  { Keeps the order of those that are the same }
  procedure Sort(Low, High: Integer);
  var
    Middle, I, J, K: Integer;
    Both: array of Integer;
  begin
    if Low >= High then Exit;
    Middle := (Low + High) div 2;
    Sort(Low, Middle);
    Sort(Middle + 1, High);
    Both := nil;
    SetLength(Both, High - Low + 1);
    I := Low;
    J := Middle + 1;
    for K := 0 to High - Low do
      if (J > High) or (I <= Middle) and (CompareRows(Order[I], Order[J]) <= 0) then
      begin
        Both[K] := Order[I];
        Inc(I);
      end
      else
      begin
        Both[K] := Order[J];
        Inc(J);
      end;
    for K := 0 to High - Low do
      Order[Low + K] := Both[K];
  end;

  function Cell(const Column: TReportColumn; First, Last: Integer): string;
  var
    I, J, N: Integer;
    Sum: Double;
    Found, Counts: array of Integer;
  begin
    if (Column.Sum = rsTotal) and (Column.Field in NumberFields) then
    begin
      Sum := 0;
      for I := First to Last do
        Sum := Sum + Entries[Order[I]].Numbers[Column.Field];
      Exit(NumberOf(Column.Field, Sum));
    end;
    Found := nil;
    Counts := nil;
    for I := First to Last do
    begin
      N := 0;
      while (N < Length(Found)) and (Compare(Found[N], Order[I], Column.Field) < 0) do
        Inc(N);
      if (N < Length(Found)) and (Compare(Found[N], Order[I], Column.Field) = 0) then
      begin
        Inc(Counts[N]);
        Continue;
      end;
      Insert(Order[I], Found, N);
      Insert(1, Counts, N);
    end;
    Result := '';
    for J := 0 to High(Found) do
    begin
      if TextOf(Found[J], Column.Field) = '' then Continue;
      if Result <> '' then Result := Result + ', ';
      if (Column.Sum = rsSubtotals) and (Column.Field in NumberFields) then
        Result := Result + NumberOf(Column.Field,
          Entries[Found[J]].Numbers[Column.Field] * Counts[J])
      else
        Result := Result + TextOf(Found[J], Column.Field);
      if Column.Sum = rsCounts then Result := Result + ' (' + IntToStr(Counts[J]) + ')';
    end;
  end;

var
  I, J, N: Integer;
  Back: TPlace3;
  Box: TBox3;
begin
  Result := Default(TReportTable);
  Units := Model.Units;
  if Style.OwnUnits then Units := Style.Units;
  Columns := nil;
  for I := 0 to High(Style.Columns) do
    if Style.Columns[I].Groups then Columns := Columns + [Style.Columns[I]];
  for I := 0 to High(Style.Columns) do
    if not Style.Columns[I].Groups then Columns := Columns + [Style.Columns[I]];
  SetLength(Result.Titles, Length(Columns));
  for I := 0 to High(Columns) do
  begin
    Result.Titles[I] := Columns[I].Title;
    if Result.Titles[I] = '' then Result.Titles[I] := Titles[Columns[I].Field];
  end;
  State := Model.Whole;
  Parts := nil;
  SetLength(Parts, Length(State.Parts));
  Entries := nil;
  Count := 0;
  Back := NoPlace3;
  if Style.OnlySelected then
  begin
    { In an open part, where the places are seen from there }
    State.Places := Model.Copy.Places;
    if (Model.NumOpen > 0) and
      not InvertPlace(Model.OpenPartAt(Model.NumOpen - 1).World, Back) then Back := NoPlace3;
    Walk(State.Places, Back, 2 + Model.NumOpen, '', 1, False);
  end
  else
  begin
    if HasLevel(Style.Levels, 1) then
    begin
      N := NewEntry(1, '모델', '모델');
      Box := Model.Box;
      if Box.Filled then
      begin
        Entries[N].Numbers[rfLengthX] := Box.Max.X - Box.Min.X;
        Entries[N].Numbers[rfLengthY] := Box.Max.Y - Box.Min.Y;
        Entries[N].Numbers[rfLengthZ] := Box.Max.Z - Box.Min.Z;
      end;
    end;
    Walk(State.Places, NoPlace3, 2, '', 1, True);
  end;
  Order := nil;
  SetLength(Order, Count);
  for I := 0 to Count - 1 do
    Order[I] := I;
  Sort(0, Count - 1);
  Starts := nil;
  for I := 0 to Count - 1 do
    if (I = 0) or (CompareRows(Order[I - 1], Order[I]) <> 0) then Starts := Starts + [I];
  SetLength(Result.Rows, Length(Starts));
  for I := 0 to High(Starts) do
  begin
    N := Count - 1;
    if I < High(Starts) then N := Starts[I + 1] - 1;
    SetLength(Result.Rows[I], Length(Columns));
    for J := 0 to High(Columns) do
      Result.Rows[I][J] := Cell(Columns[J], Starts[I], N);
  end;
end;

{ Files }

function ReportAsCsv(const Table: TReportTable): string;

  function Quoted(const Text: string): string;
  begin
    Result := Text;
    if Text.IndexOfAny([',', '"', #10, #13]) < 0 then Exit;
    Result := '"' + StringReplace(Text, '"', '""', [rfReplaceAll]) + '"';
  end;

  function Line(const Cells: array of string): string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to High(Cells) do
    begin
      if I > 0 then Result := Result + ',';
      Result := Result + Quoted(Cells[I]);
    end;
    Result := Result + #13#10;
  end;

var
  I: Integer;
begin
  Result := Line(Table.Titles);
  for I := 0 to High(Table.Rows) do
    Result := Result + Line(Table.Rows[I]);
end;

function ReportStyleToText(const Style: TReportStyle): string;
var
  Root, Item: TJSONObject;
  List: TJSONArray;
  I: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('name', Style.Name);
    if Style.OnlySelected then Root.Add('only selected', True);
    if Style.Levels <> '' then Root.Add('levels', Style.Levels);
    if Style.OwnUnits then
    begin
      Item := TJSONObject.Create;
      Root.Add('units', Item);
      Item.Add('format', FormatNames[Style.Units.Format]);
      Item.Add('unit', UnitNames[Style.Units.LengthUnit]);
      Item.Add('precision', Style.Units.Precision);
      if Style.Units.Bare then Item.Add('bare', True);
    end;
    List := TJSONArray.Create;
    Root.Add('columns', List);
    for I := 0 to High(Style.Columns) do
    begin
      Item := TJSONObject.Create;
      List.Add(Item);
      Item.Add('field', FieldNames[Style.Columns[I].Field]);
      if Style.Columns[I].Title <> '' then Item.Add('title', Style.Columns[I].Title);
      Item.Add('sum', SumNames[Style.Columns[I].Sum]);
      if Style.Columns[I].Groups then Item.Add('groups', True);
    end;
    Result := Root.FormatJSON;
  finally
    Root.Free;
  end;
end;

function TextToReportStyle(const Text: string): TReportStyle;
var
  Data: TJSONData;
  Root, Item: TJSONObject;
  List: TJSONArray;
  I: Integer;
  Field, Found: TReportField;
  Known: Boolean;
  Sum: TReportSum;
  Shape: TUnitFormat;
  Size: TLengthUnit;
  Column: TReportColumn;
begin
  Result := Default(TReportStyle);
  Result.Units := Millimeters;
  Data := nil;
  try
    try
      Data := GetJSON(Text);
      Root := Data as TJSONObject;
      Result.Name := Root.Get('name', '');
      Result.OnlySelected := Root.Get('only selected', False);
      Result.Levels := Root.Get('levels', '');
      Result.OwnUnits := Root.IndexOfName('units') >= 0;
      if Result.OwnUnits then
      begin
        Item := Root.Objects['units'];
        for Shape := Low(TUnitFormat) to High(TUnitFormat) do
          if Item.Get('format', '') = FormatNames[Shape] then Result.Units.Format := Shape;
        for Size := Low(TLengthUnit) to High(TLengthUnit) do
          if Item.Get('unit', '') = UnitNames[Size] then Result.Units.LengthUnit := Size;
        Result.Units.Precision := EnsureRange(Item.Get('precision', 1), 0, MostPrecision);
        Result.Units.Bare := Item.Get('bare', False);
      end;
      List := Root.Arrays['columns'];
      for I := 0 to List.Count - 1 do
      begin
        Item := List.Objects[I];
        Known := False;
        Found := rfName;
        for Field := Low(TReportField) to High(TReportField) do
          if Item.Get('field', '') = FieldNames[Field] then
          begin
            Known := True;
            Found := Field;
          end;
        { One of a newer version }
        if not Known then Continue;
        Column := Default(TReportColumn);
        Column.Field := Found;
        Column.Title := Item.Get('title', '');
        Column.Groups := Item.Get('groups', False);
        for Sum := Low(TReportSum) to High(TReportSum) do
          if Item.Get('sum', '') = SumNames[Sum] then Column.Sum := Sum;
        Result.Columns := Result.Columns + [Column];
      end;
    except
      on Exception do
        raise ESketchError.Create('보고서 양식을 읽을 수 없습니다.');
    end;
  finally
    Data.Free;
  end;
end;

{ TSketchReport }

constructor TSketchReport.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FStyle := DefaultReport;
end;

procedure TSketchReport.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  if FModeler <> nil then FModeler.FreeNotification(Self);
end;

procedure TSketchReport.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then FModeler := nil;
end;

function TSketchReport.Table: TReportTable;
begin
  Result := Default(TReportTable);
  if FModeler <> nil then Result := MakeReport(FModeler.Model, FStyle);
end;

procedure TSketchReport.SaveToFile(const FileName: string);
const
  { Without it spreadsheets do not know that it is UTF-8. }
  Mark = #$EF#$BB#$BF;
var
  Text: RawByteString;
  Stream: TFileStream;
begin
  Text := Mark + ReportAsCsv(Table);
  try
    Stream := TFileStream.Create(FileName, fmCreate);
    try
      Stream.WriteBuffer(Text[1], Length(Text));
    finally
      Stream.Free;
    end;
  except
    on E: EStreamError do
      raise ESketchError.Create('보고서를 저장할 수 없습니다: ' + E.Message);
  end;
end;

initialization
  RegisterClasses([TSketchReport]);
end.
