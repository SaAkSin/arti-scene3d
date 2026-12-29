{ Text as a body: the outlines of its letters become faces, and those get a thickness. }
unit Scene3D.Sketch.Letters;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, fpjson, jsonparser, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Outlines;

type
  TLetterAlign = (laLeft, laCenter, laRight);

  TLetterStyle = record
    { With line breaks between the lines }
    Text: string;
    Font: TLetterFont;
    Align: TLetterAlign;
    { Of a capital letter, in millimeters }
    Height: Double;
    { Without it there are only edges. }
    Filled: Boolean;
    { Zero leaves the letters flat, a little above the plane that they are put on. }
    Thickness: Double;
  end;

const
  MaxLetters = 1000;

function DefaultLetters: TLetterStyle;
{ The text is read along X, up is Y, and it gets thicker along Z. Its lower left corner is at
  the origin. Nothing comes back for a text of spaces. Raises ESketchError when it cannot be
  made. }
function LetterContent(const Style: TLetterStyle): TSketchContent;
{ A style as one text for the Letters of a part, and back. False when it is not one. }
function LettersToText(const Style: TLetterStyle): string;
function TextToLetters(const Text: string; out Style: TLetterStyle): Boolean;

implementation

const
  { Sides that turn less look like one round surface. }
  RoundTurn = 30;
  { Of the height. In the plane of a face, flat letters would flicker. }
  FlatRise = 0.002;
  AlignNames: array[TLetterAlign] of string = ('left', 'center', 'right');

type
  TLoopList = array of TVectors;

function DefaultLetters: TLetterStyle;
begin
  Result := Default(TLetterStyle);
{$ifdef DARWIN}
  Result.Font.Name := 'Apple SD Gothic Neo';
{$else}
{$ifdef WINDOWS}
  Result.Font.Name := 'Malgun Gothic';
{$else}
  Result.Font.Name := 'Sans';
{$endif}
{$endif}
  Result.Height := 250;
  Result.Filled := True;
  Result.Thickness := 25;
end;

function LettersToText(const Style: TLetterStyle): string;
var
  Item: TJSONObject;
begin
  Item := TJSONObject.Create;
  try
    Item.Add('text', Style.Text);
    Item.Add('font', Style.Font.Name);
    if Style.Font.Bold then Item.Add('bold', True);
    if Style.Font.Italic then Item.Add('italic', True);
    Item.Add('align', AlignNames[Style.Align]);
    Item.Add('height', Style.Height);
    if not Style.Filled then Item.Add('filled', False);
    Item.Add('thickness', Style.Thickness);
    Result := Item.AsJSON;
  finally
    Item.Free;
  end;
end;

function TextToLetters(const Text: string; out Style: TLetterStyle): Boolean;
var
  Data: TJSONData;
  Item: TJSONObject;
  Align: TLetterAlign;
begin
  Style := DefaultLetters;
  Result := False;
  if Text = '' then Exit;
  Data := nil;
  try
    Data := GetJSON(Text);
    if not (Data is TJSONObject) then Exit;
    Item := TJSONObject(Data);
    Style.Text := Item.Get('text', '');
    Style.Font.Name := Item.Get('font', Style.Font.Name);
    Style.Font.Bold := Item.Get('bold', False);
    Style.Font.Italic := Item.Get('italic', False);
    for Align := Low(Align) to High(Align) do
      if Item.Get('align', '') = AlignNames[Align] then Style.Align := Align;
    Style.Height := Item.Get('height', Style.Height);
    Style.Filled := Item.Get('filled', True);
    Style.Thickness := Item.Get('thickness', Style.Thickness);
    Result := (Style.Text <> '') and (Style.Height > 0) and (Style.Thickness >= 0);
  except
    { From a file that somebody else wrote }
    on EJSON do Result := False;
    on EJSONParser do Result := False;
  end;
  Data.Free;
end;

function LoopBox(const Loop: TVectors): TBox3;
var
  I: Integer;
begin
  Result.Clear;
  for I := 0 to High(Loop) do Result.Include(Loop[I]);
end;

{ How often the outlines go around a point }
function Turns(const Loops: TLoopList; const P: TVector3): Integer;
var
  I, J: Integer;
  A, B: TVector3;
begin
  Result := 0;
  for I := 0 to High(Loops) do
    for J := 0 to High(Loops[I]) do
    begin
      A := Loops[I][J];
      B := Loops[I][(J + 1) mod Length(Loops[I])];
      if (A.Y > P.Y) = (B.Y > P.Y) then Continue;
      if P.X >= A.X + (B.X - A.X) * (P.Y - A.Y) / (B.Y - A.Y) then Continue;
      if B.Y > A.Y then
        Inc(Result)
      else
        Dec(Result);
    end;
end;

{ Faces for what the outlines go around, joined to as few as possible }
procedure FillSheet(Sheet: TSketchModel; const Loops: TLoopList);
var
  I, J: Integer;
  T, Beside: TIndexes;
  P: TVector3;
begin
  Sheet.Clear;
  Sheet.BeginChange;
  for I := 0 to High(Loops) do
    for J := 0 to High(Loops[I]) do
      Sheet.AddEdge(Loops[I][J], Loops[I][(J + 1) mod Length(Loops[I])]);
  Sheet.JoinEdges(Sheet.NumPoints);
  Sheet.FillPlane(Vector3(0, 0, 0), Vector3(0, 0, 1));
  for I := 0 to Sheet.NumFaces - 1 do
  begin
    if Sheet.Faces[I].Dead then Continue;
    T := Sheet.Triangulate(I);
    if T = nil then Continue;
    P := Scale3(Add3(Add3(Sheet.Points[T[0]], Sheet.Points[T[1]]), Sheet.Points[T[2]]), 1 / 3);
    if Turns(Loops, P) = 0 then Sheet.EraseFace(I);
  end;
  { Where outlines overlap }
  for I := Sheet.NumEdges - 1 downto 0 do
  begin
    if Sheet.Edges[I].Dead then Continue;
    Beside := Sheet.FacesAt(I);
    if Length(Beside) <> 1 then Sheet.EraseEdge(I);
  end;
  Sheet.EndChange;
end;

type
  TBuilder = record
    Content: TSketchContent;
    NumPoints, NumEdges, NumFaces: Integer;
    function AddPoint(const P: TVector3): Integer;
    procedure AddEdge(A, B: Integer; Round: Boolean);
    procedure AddFace(const Loops: TLoops; const Normal: TVector3);
    procedure AddSheet(Sheet: TSketchModel; const Style: TLetterStyle);
    procedure Trim;
  end;

function TBuilder.AddPoint(const P: TVector3): Integer;
begin
  Result := NumPoints;
  if Result = Length(Content.Points) then
    SetLength(Content.Points, Result * 2 + 64);
  Content.Points[Result] := P;
  Inc(NumPoints);
end;

procedure TBuilder.AddEdge(A, B: Integer; Round: Boolean);
begin
  if NumEdges = Length(Content.Edges) then
    SetLength(Content.Edges, NumEdges * 2 + 64);
  Content.Edges[NumEdges] := Default(TSketchEdge);
  Content.Edges[NumEdges].A := A;
  Content.Edges[NumEdges].B := B;
  Content.Edges[NumEdges].Soft := Round;
  Content.Edges[NumEdges].Smooth := Round;
  Inc(NumEdges);
end;

procedure TBuilder.AddFace(const Loops: TLoops; const Normal: TVector3);
begin
  if NumFaces = Length(Content.Faces) then
    SetLength(Content.Faces, NumFaces * 2 + 64);
  Content.Faces[NumFaces] := Default(TSketchFace);
  Content.Faces[NumFaces].Loops := Loops;
  Content.Faces[NumFaces].Normal := Normal;
  Inc(NumFaces);
end;

procedure TBuilder.AddSheet(Sheet: TSketchModel; const Style: TLetterStyle);
var
  { The number of each point in front, and the one behind it }
  Front, Back: TIndexes;
  Risen: array of Boolean;
  Thick: Boolean;
  Rise: Double;
  I, J, K, N, A, B: Integer;
  Loops, Behind, Side: TLoops;
  Way, Next: TVector3;

  function Direction(A, B: Integer): TVector3;
  begin
    Result := Normalize3(Sub3(Sheet.Points[B], Sheet.Points[A]));
  end;

begin
  Thick := Style.Filled and (Style.Thickness > 0);
  Rise := Style.Thickness;
  if not Thick then Rise := Style.Height * FlatRise;
  Front := nil;
  Back := nil;
  Risen := nil;
  SetLength(Front, Sheet.NumPoints);
  SetLength(Back, Sheet.NumPoints);
  SetLength(Risen, Sheet.NumPoints);
  for I := 0 to Sheet.NumPoints - 1 do
  begin
    if Thick then Back[I] := AddPoint(Sheet.Points[I]);
    Front[I] := AddPoint(Add3(Sheet.Points[I], Vector3(0, 0, Rise)));
  end;
  for I := 0 to Sheet.NumEdges - 1 do
  begin
    AddEdge(Front[Sheet.Edges[I].A], Front[Sheet.Edges[I].B], False);
    if Thick then AddEdge(Back[Sheet.Edges[I].A], Back[Sheet.Edges[I].B], False);
  end;
  if not Style.Filled then Exit;
  for I := 0 to Sheet.NumFaces - 1 do
  begin
    Loops := nil;
    Behind := nil;
    SetLength(Loops, Length(Sheet.Faces[I].Loops));
    SetLength(Behind, Length(Loops));
    for J := 0 to High(Loops) do
    begin
      N := Length(Sheet.Faces[I].Loops[J]);
      SetLength(Loops[J], N);
      SetLength(Behind[J], N);
      for K := 0 to N - 1 do
      begin
        A := Sheet.Faces[I].Loops[J][K];
        B := Sheet.Faces[I].Loops[J][(K + 1) mod N];
        Loops[J][K] := Front[A];
        Behind[J][N - 1 - K] := Back[A];
        if not Thick then Continue;
        { The inside is at the left of the way from A to B. }
        Way := Direction(A, B);
        Side := nil;
        SetLength(Side, 1);
        Side[0] := TIndexes.Create(Back[A], Back[B], Front[B], Front[A]);
        AddFace(Side, Vector3(Way.Y, -Way.X, 0));
        if Risen[B] then Continue;
        Risen[B] := True;
        Next := Direction(B, Sheet.Faces[I].Loops[J][(K + 2) mod N]);
        AddEdge(Back[B], Front[B], Dot3(Way, Next) > Cos(DegToRad(RoundTurn)));
      end;
    end;
    AddFace(Loops, Vector3(0, 0, 1));
    if Thick then AddFace(Behind, Vector3(0, 0, -1));
  end;
end;

procedure TBuilder.Trim;
begin
  SetLength(Content.Points, NumPoints);
  SetLength(Content.Edges, NumEdges);
  SetLength(Content.Faces, NumFaces);
end;

{ Outlines whose boxes touch, each time one of the lists }
procedure FindGroups(const Loops: TLoopList; out Groups: TIndexLists);
var
  Boxes: array of TBox3;
  Group: TIndexes;
  I, J, K, Old: Integer;
begin
  Boxes := nil;
  Group := nil;
  Groups := nil;
  SetLength(Boxes, Length(Loops));
  SetLength(Group, Length(Loops));
  SetLength(Groups, Length(Loops));
  for I := 0 to High(Loops) do
  begin
    Boxes[I] := LoopBox(Loops[I]);
    Group[I] := I;
    for J := 0 to I - 1 do
    begin
      if (Boxes[J].Max.X < Boxes[I].Min.X) or (Boxes[I].Max.X < Boxes[J].Min.X) or
        (Boxes[J].Max.Y < Boxes[I].Min.Y) or (Boxes[I].Max.Y < Boxes[J].Min.Y) or
        (Group[J] = Group[I]) then Continue;
      Old := Group[J];
      for K := 0 to I do
        if Group[K] = Old then Group[K] := Group[I];
    end;
  end;
  for I := 0 to High(Loops) do
    Groups[Group[I]] := Groups[Group[I]] + [I];
end;

function LetterContent(const Style: TLetterStyle): TSketchContent;
var
  Lines: TStringList;
  Found: array of TLetterLine;
  All, Some: TLoopList;
  Groups: TIndexLists;
  Measure: TLetterLine;
  Box: TBox3;
  I, J, K: Integer;
  Step, Size, Wide, Left: Double;
  P: TVector3;
  Builder: TBuilder;
  Sheet: TSketchModel;
begin
  Result := Default(TSketchContent);
  if Length(UTF8Decode(Style.Text)) > MaxLetters then
    raise ESketchError.CreateFmt('글자는 %d자까지 만들 수 있습니다.', [MaxLetters]);
  if Style.Height <= 0 then
    raise ESketchError.Create('글자의 높이는 0보다 커야 합니다.');
  if not FindOutlines('H', Style.Font, Measure, Step) then
    raise ESketchError.Create('이 컴퓨터에서는 글꼴을 읽을 수 없습니다.');
  Box.Clear;
  for I := 0 to High(Measure.Loops) do
    for J := 0 to High(Measure.Loops[I]) do Box.Include(Measure.Loops[I][J]);
  { A font of pictures may have none. }
  Size := Style.Height / 700;
  if Box.Filled and (Box.Max.Y > Box.Min.Y) then
    Size := Style.Height / (Box.Max.Y - Box.Min.Y);
  Lines := TStringList.Create;
  Sheet := TSketchModel.Create;
  try
    Lines.Text := Style.Text;
    Found := nil;
    SetLength(Found, Lines.Count);
    Wide := 0;
    for I := 0 to Lines.Count - 1 do
      if Trim(Lines[I]) <> '' then
      begin
        FindOutlines(TrimRight(Lines[I]), Style.Font, Found[I], Step);
        Wide := Max(Wide, Found[I].Width);
      end;
    All := nil;
    Box.Clear;
    for I := 0 to High(Found) do
    begin
      Left := 0;
      if Style.Align <> laLeft then Left := Wide - Found[I].Width;
      if Style.Align = laCenter then Left := Left / 2;
      for J := 0 to High(Found[I].Loops) do
      begin
        SetLength(All, Length(All) + 1);
        SetLength(All[High(All)], Length(Found[I].Loops[J]));
        for K := 0 to High(Found[I].Loops[J]) do
        begin
          P := Found[I].Loops[J][K];
          P := Vector3((P.X + Left) * Size, (P.Y - Step * I) * Size, 0);
          All[High(All)][K] := P;
          Box.Include(P);
        end;
      end;
    end;
    for I := 0 to High(All) do
      for J := 0 to High(All[I]) do
        All[I][J] := Sub3(All[I][J], Box.Min);
    FindGroups(All, Groups);
    Builder := Default(TBuilder);
    for I := 0 to High(Groups) do
    begin
      if Groups[I] = nil then Continue;
      Some := nil;
      SetLength(Some, Length(Groups[I]));
      for J := 0 to High(Some) do Some[J] := All[Groups[I][J]];
      FillSheet(Sheet, Some);
      Builder.AddSheet(Sheet, Style);
    end;
    Builder.Trim;
    Result := Builder.Content;
  finally
    Sheet.Free;
    Lines.Free;
  end;
end;

end.
