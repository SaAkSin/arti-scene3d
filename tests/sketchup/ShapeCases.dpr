{ Does what cases.txt says with TSketchModel, and writes what is there after each case as one
  line of JSON. shapes.rb does the same in SketchUp, and compare.py shows the differences.
  ShapeCases <cases.txt> <answer> }
program ShapeCases;

{$mode delphi}{$H+}

uses
  SysUtils, Classes, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Meet,
  Scene3D.Sketch.Units, Scene3D.Sketch.Solid;

const
  { As in lengths.rb }
  Lengths: array[0..21] of Double = (0, 0.04, 0.06, 0.4, 1, 3.175, 12.7, 25.4, 25.5, 299.9,
    304.7, 304.8, 304.79, 1000, 1234.5678, 2438.4, 2500.05, 99999.96, 1234567.891, -12.7,
    -330.2, -1234.56);

  Paints: array[0..1] of string = ('red', 'blue');

  { A case that ends with "solid *" is one for each of them. }
  Tools: array[TSolidTool] of string = ('shell', 'union', 'intersect', 'subtract', 'trim',
    'split');

var
  Model, Root: TSketchModel;
  Dots: TFormatSettings;
  Path: TSketchPath;

function Point(const Text: string): TVector3;
var
  Parts: TStringArray;
begin
  Parts := Text.Split([',']);
  Result := Vector3(StrToFloat(Parts[0], Dots), StrToFloat(Parts[1], Dots),
    StrToFloat(Parts[2], Dots));
end;

function Points(Words: TStringList): TVectors;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Words.Count - 1);
  for I := 1 to Words.Count - 1 do Result[I - 1] := Point(Words[I]);
end;

function Middle(const P: TVectors): TVector3;
var
  I: Integer;
begin
  Result := Vector3(0, 0, 0);
  for I := 0 to High(P) do Result := Add3(Result, Scale3(P[I], 1 / Length(P)));
end;

{ Whether a point in the plane of a loop is inside of it }
function InLoop(const P: TVector3; const Loop: TIndexes; const Normal: TVector3): Boolean;
var
  I: Integer;
  Sum: Double;
  A, B: TVector3;
begin
  Sum := 0;
  for I := 0 to High(Loop) do
  begin
    A := Sub3(Model.Points[Loop[I]], P);
    B := Sub3(Model.Points[Loop[(I + 1) mod Length(Loop)]], P);
    Sum := Sum + ArcTan2(Dot3(Cross3(A, B), Normal), Dot3(A, B));
  end;
  Result := Abs(Sum) > 3;
end;

function FaceWith(const P: TVector3): Integer;
var
  I, J: Integer;
  Inside: Boolean;
begin
  for I := 0 to Model.NumFaces - 1 do
    with Model.Faces[I] do
    begin
      if Dead or (Abs(Dot3(Sub3(P, Model.Points[Loops[0][0]]), Normal)) > 0.01) then Continue;
      Inside := InLoop(P, Loops[0], Normal);
      for J := 1 to High(Loops) do
        if InLoop(P, Loops[J], Normal) then Inside := False;
      if Inside then Exit(I);
    end;
  raise Exception.Create('no face there');
end;

function EdgeWith(const P: TVector3): Integer;
var
  I: Integer;
  Best, Far: Double;
begin
  Result := -1;
  Best := 1e30;
  for I := 0 to Model.NumEdges - 1 do
    with Model.Edges[I] do
    begin
      if Dead then Continue;
      Far := Length3(Sub3(Scale3(Add3(Model.Points[A], Model.Points[B]), 0.5), P));
      if Far >= Best then Continue;
      Best := Far;
      Result := I;
    end;
end;

function PointWith(const P: TVector3): Integer;
begin
  for Result := 0 to Model.NumPoints - 1 do
    if Length3(Sub3(Model.Points[Result], P)) < 0.01 then Exit;
  raise Exception.Create('no point there');
end;

procedure TakeFace(const Place: string);
begin
  Model.SelectNone;
  Model.SelectFace(FaceWith(Point(Place)), True);
end;

procedure TakePath(const Corners: TVectors);
var
  I: Integer;
begin
  Path := Default(TSketchPath);
  Path.Points := Corners;
  Path.Closed := Length3(Sub3(Corners[0], Corners[High(Corners)])) < 0.001;
  if Path.Closed then SetLength(Path.Points, High(Corners));
  SetLength(Path.Curves, Length(Corners) - 1);
  for I := 0 to High(Path.Curves) do Path.Curves[I] := 0;
end;

procedure DrawBox(const A, B: TVector3);
begin
  Model.DrawPath([A, Vector3(B.X, A.Y, A.Z), Vector3(B.X, B.Y, A.Z), Vector3(A.X, B.Y, A.Z)],
    True, False);
  Model.EndChange;
  Model.BeginChange;
  Model.PushPull(FaceWith(Scale3(Add3(A, Vector3(B.X, B.Y, A.Z)), 0.5)), B.Z - A.Z);
end;

procedure DrawCircle(Words: TStringList);
var
  Corners: TVectors;
  Center, Normal, X, Y: TVector3;
  I, Count: Integer;
  Radius: Double;
begin
  Center := Point(Words[1]);
  Normal := Normalize3(Point(Words[2]));
  Radius := StrToFloat(Words[3], Dots);
  Count := StrToInt(Words[4]);
  X := Vector3(1, 0, 0);
  Y := Cross3(Normal, X);
  Corners := nil;
  SetLength(Corners, Count);
  for I := 0 to Count - 1 do
    Corners[I] := Add3(Center, Add3(Scale3(X, Radius * Cos(2 * Pi * I / Count)),
      Scale3(Y, Radius * Sin(2 * Pi * I / Count))));
  Model.DrawPath(Corners, True, True);
  Path := Default(TSketchPath);
  Path.Points := Corners;
  Path.Closed := True;
  SetLength(Path.Curves, Count);
  for I := 0 to Count - 1 do Path.Curves[I] := 1;
end;

function Text(Value: Double): string;
begin
  Value := RoundTo(Value, -2);
  if Abs(Value) < 0.005 then Value := 0;
  Result := FloatToStr(Value, Dots);
end;

function PointText(const P: TVector3): string;
begin
  Result := '[' + Text(P.X) + ',' + Text(P.Y) + ',' + Text(P.Z) + ']';
end;

function AreaOf(const Content: TSketchContent; Face: Integer): Double;
var
  I, J: Integer;
  Sum, Start: TVector3;
begin
  Sum := Vector3(0, 0, 0);
  with Content.Faces[Face] do
  begin
    Start := Content.Points[Loops[0][0]];
    for I := 0 to High(Loops) do
      for J := 0 to High(Loops[I]) do
        Sum := Add3(Sum, Cross3(Sub3(Content.Points[Loops[I][J]], Start),
          Sub3(Content.Points[Loops[I][(J + 1) mod Length(Loops[I])]], Start)));
    Result := Dot3(Sum, Normal) / 2;
  end;
end;

{ The materials are always these two. }
function PaintName(Material: Integer): string;
begin
  Result := '';
  if Material > 0 then Result := Paints[Material - 1];
end;

{ What is in groups counts too, at its place in the world. }
function Shape: string;
var
  Edges, Faces, Colors, Groups: string;

  procedure Add(var List: string; const Item: string);
  begin
    if List <> '' then List := List + ',';
    List := List + Item;
  end;

  procedure AddShape(const Content: TSketchContent);
  var
    I, K: Integer;
    Corners: string;
  begin
    for I := 0 to High(Content.Edges) do
      with Content.Edges[I] do
        if not Dead then
          Add(Edges, '[[' + PointText(Content.Points[A]) + ',' + PointText(Content.Points[B]) +
            '],"' + Copy('s', 1, Ord(Soft)) + Copy('m', 1, Ord(Smooth)) + '"]');
    for I := 0 to High(Content.Faces) do
      with Content.Faces[I] do
      begin
        if Dead then Continue;
        Corners := '';
        for K := 0 to High(Loops[0]) do Add(Corners, PointText(Content.Points[Loops[0][K]]));
        Add(Faces, '[' + Text(AreaOf(Content, I)) + ',' + PointText(Normal) + ',' +
          IntToStr(Length(Loops)) + ',[' + Corners + ']]');
        if (Paint.Front > 0) or (Paint.Back > 0) then
          Add(Colors, '[' + Text(AreaOf(Content, I)) + ',' + PointText(Normal) + ',"' +
            PaintName(Paint.Front) + '","' + PaintName(Paint.Back) + '"]');
      end;
  end;

var
  I, Count, Material: Integer;
  Content: TSketchContent;
begin
  Edges := '';
  Faces := '';
  Colors := '';
  Groups := '';
  AddShape(Model.Content);
  Count := 0;
  for I := 0 to Model.NumPlaces - 1 do
    if not Model.Places[I].Dead then
    begin
      Inc(Count);
      Material := Model.Places[I].Paint;
      { Else its faces would have the material of the group. }
      Model.PaintPlace(I, 0);
      Content := Model.PlacedContent(I, False);
      AddShape(Content);
      Add(Groups, '["' + Model.Places[I].Name + '",' + Text(SolidVolume(Content) / 1e6) +
        ',"' + PaintName(Material) + '"]');
    end;
  Result := '"edges":[' + Edges + '],"faces":[' + Faces + '],"paints":[' + Colors +
    '],"groups":' + IntToStr(Count) + ',"parts":[' + Groups + ']';
end;

procedure SelectAll;
var
  I: Integer;
begin
  Model.SelectNone;
  for I := 0 to Model.NumFaces - 1 do Model.SelectFace(I, True);
  for I := 0 to Model.NumEdges - 1 do Model.SelectEdge(I, True);
end;

procedure BeginModel;
var
  Material: TSketchMaterial;
  Name: string;
begin
  Model.BeginChange;
  for Name in Paints do
  begin
    Material := Default(TSketchMaterial);
    Material.Name := Name;
    Material.Opacity := 1;
    Model.AddMaterial(Material);
  end;
end;

procedure DoStep(Words: TStringList);
var
  Group: TSketchContent;
  Verb: string;
  Size: Double;
  Tool: TSolidTool;
begin
  Verb := Words[0];
  if Verb = 'poly' then
    Model.DrawPath(Points(Words), True, False)
  else if Verb = 'polyr' then
  begin
    { A new face looks up. }
    Model.DrawPath(Points(Words), True, False);
    Model.SelectNone;
    Model.SelectFace(FaceWith(Middle(Points(Words))), True);
    Model.ReverseSelected;
  end
  else if Verb = 'line' then
    Model.DrawPath(Points(Words), False, False)
  else if Verb = 'path' then
  begin
    TakePath(Points(Words));
    Model.DrawPath(Points(Words), False, False);
  end
  else if Verb = 'circle' then
    DrawCircle(Words)
  else if Verb = 'post' then
  begin
    DrawCircle(Words);
    Model.EndChange;
    Model.BeginChange;
    Size := StrToFloat(Words[5], Dots);
    if Dot3(Model.Faces[FaceWith(Point(Words[1]))].Normal, Point(Words[2])) < 0 then
      Size := -Size;
    Model.PushPull(FaceWith(Point(Words[1])), Size);
  end
  else if Verb = 'box' then
    DrawBox(Point(Words[1]), Point(Words[2]))
  else if Verb = 'push' then
    Model.PushPull(FaceWith(Point(Words[1])), StrToFloat(Words[2], Dots))
  else if Verb = 'follow' then
  begin
    if not Model.FollowMe(FaceWith(Point(Words[1])), Path) then
      raise Exception.Create('refused');
  end
  else if Verb = 'erase' then
    Model.EraseEdge(EdgeWith(Point(Words[1])))
  else if Verb = 'paint' then
    Model.PaintFace(FaceWith(Point(Words[1])), Ord(Words[2] = Paints[1]) + 1, False)
  else if Verb = 'movev' then
    Model.MovePoint(PointWith(Point(Words[1])), Point(Words[2]))
  else if Verb = 'movee' then
  begin
    Model.SelectNone;
    Model.SelectEdge(EdgeWith(Point(Words[1])), True);
    Model.MoveSelected(Point(Words[2]));
  end
  else if Verb = 'movef' then
  begin
    TakeFace(Words[1]);
    Model.MoveSelected(Point(Words[2]));
  end
  else if Verb = 'turnf' then
  begin
    TakeFace(Words[1]);
    Model.RotateSelected(Point(Words[2]), Point(Words[3]),
      DegToRad(StrToFloat(Words[4], Dots)));
  end
  else if Verb = 'sizef' then
  begin
    TakeFace(Words[1]);
    Size := StrToFloat(Words[3], Dots);
    Model.ScaleSelected(Point(Words[2]), Vector3(Size, Size, Size));
  end
  else if Verb = 'flip' then
  begin
    TakeFace(Words[1]);
    Model.ReverseSelected;
  end
  else if Verb = 'eraseface' then
    Model.EraseFace(FaceWith(Point(Words[1])))
  else if Verb = 'group' then
  begin
    Root := Model;
    Model := TSketchModel.Create;
    BeginModel;
  end
  else if Verb = 'end' then
  begin
    Model.EndChange;
    Group := Model.Content;
    Model.Free;
    Model := Root;
    Root := nil;
    Model.SelectNone;
    Model.SelectPlace(Model.AddGroup('', Group), True);
    if Words.Count > 1 then
      Model.PaintPlace(Model.NumPlaces - 1, Ord(Words[1] = Paints[1]) + 1);
  end
  else if Verb = 'turng' then
    Model.RotateSelected(Point(Words[1]), Point(Words[2]), DegToRad(StrToFloat(Words[3], Dots)))
  else if Verb = 'solid' then
  begin
    for Tool in TSolidTool do
      if (Words[1] = Tools[Tool]) and
        (CombinePlaces(Model, Model.NumPlaces - 2, Model.NumPlaces - 1, Tool) <> saDone) then
        raise Exception.Create('refused');
  end
  else if Verb = 'explode' then
    Model.ExplodeSelected
  else if Verb = 'meet' then
  begin
    SelectAll;
    MeetSelected(Model, mrModel);
  end
  else
    raise Exception.Create('what is ' + Verb + '?');
end;

{ Makes one case for each tool of those that end with "solid *" }
procedure SpreadTools(Lines: TStringList);
var
  All: TStringList;
  I, J, First: Integer;
  Tool: TSolidTool;
begin
  All := TStringList.Create;
  try
    First := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      if Copy(Lines[I], 1, 5) = 'case ' then First := All.Count;
      All.Add(Lines[I]);
      if Lines[I] <> 'solid *' then Continue;
      J := All.Count - 1;
      for Tool in TSolidTool do
      begin
        All.Add(All[First] + '-' + Tools[Tool]);
        All.AddStrings(All.ToStringArray(First + 1, J - 1));
        All.Add('solid ' + Tools[Tool]);
      end;
      for J := J downto First do All.Delete(J);
    end;
    Lines.Assign(All);
  finally
    All.Free;
  end;
end;

procedure RunCases(const Source, Target: string);
var
  Lines, Words, Answer: TStringList;
  I: Integer;
  Name, Problem: string;

  procedure Finish;
  begin
    if Name = '' then Exit;
    if Problem <> '' then
      Answer.Add('{"case":"' + Name + '","error":"' + Problem + '"}')
    else
      Answer.Add('{"case":"' + Name + '",' + Shape + '}');
    Model.EndChange;
  end;

begin
  Lines := TStringList.Create;
  Words := TStringList.Create;
  Answer := TStringList.Create;
  try
    Words.Delimiter := ' ';
    Lines.LoadFromFile(Source);
    SpreadTools(Lines);
    Name := '';
    Problem := '';
    for I := 0 to Lines.Count - 1 do
    begin
      Words.DelimitedText := Trim(Lines[I]);
      if Words.Count = 0 then Continue;
      if Words[0] = 'case' then
      begin
        Finish;
        if Root <> nil then
        begin
          Model.Free;
          Model := Root;
          Root := nil;
          Model.EndChange;
        end;
        Name := Words[1];
        Problem := '';
        Model.Clear;
        BeginModel;
        Continue;
      end;
      if Problem <> '' then Continue;
      try
        DoStep(Words);
        { As a step of its own, so that faces close as when one draws }
        Model.EndChange;
        Model.BeginChange;
      except
        on E: Exception do Problem := E.Message;
      end;
    end;
    Finish;
    Answer.SaveToFile(Target);
  finally
    Answer.Free;
    Words.Free;
    Lines.Free;
  end;
end;

{ The same lines as lengths.rb }
procedure WriteLengths(const Target: string);
const
  Kinds: array[0..7] of TUnitFormat = (ufDecimal, ufDecimal, ufDecimal, ufDecimal, ufDecimal,
    ufArchitectural, ufEngineering, ufFractional);
  Codes: array[0..7] of string = ('0,0', '0,1', '0,2', '0,3', '0,4', '1,0', '2,1', '3,0');
  LengthUnits: array[0..7] of TLengthUnit = (luInch, luFoot, luMillimeter, luCentimeter, luMeter,
    luInch, luFoot, luInch);
  Digits: array[0..4] of Integer = (0, 1, 2, 3, 6);
var
  Answer: TStringList;
  Units: TSketchUnits;
  I, J, K, Bare: Integer;
  Line: string;
begin
  Answer := TStringList.Create;
  try
    for I := 0 to High(Kinds) do
      for J := 0 to High(Digits) do
        for Bare := 0 to 1 do
        begin
          Units := Millimeters;
          Units.Format := Kinds[I];
          Units.LengthUnit := LengthUnits[I];
          Units.Precision := Digits[J];
          Units.Bare := Bare = 1;
          Line := '';
          for K := 0 to High(Lengths) do
          begin
            if K > 0 then Line := Line + ',';
            Line := Line + '"' + StringReplace(LengthText(Lengths[K], Units), '"', '\"',
              [rfReplaceAll]) + '"';
          end;
          Answer.Add('[' + Codes[I] + ',' + IntToStr(Digits[J]) + ',' + IntToStr(Bare) + ',[' +
            Line + ']]');
        end;
    Answer.SaveToFile(Target);
  finally
    Answer.Free;
  end;
end;

begin
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Root := nil;
  Model := TSketchModel.Create;
  try
    RunCases(ParamStr(1), ParamStr(2));
    if ParamCount > 2 then WriteLengths(ParamStr(3));
  finally
    Model.Free;
  end;
end.
