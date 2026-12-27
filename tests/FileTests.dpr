{ Tests of the files that other programs read and write. See tests/run.sh. }
program FileTests;

uses
  {$ifdef UNIX}cwstring, {$endif} Types, SysUtils, Classes, Math, Vcl.Graphics, Vcl.Backend.Headless,
  Scene3D.Geometry,
  Scene3D.Sketch.Model, Scene3D.Sketch.Mesh, Scene3D.Sketch.MeshBuild, Scene3D.Sketch.Export,
  Scene3D.Sketch.Import, Scene3D.Sketch.Look, Scene3D.Sketch.Notes, Scene3D.Sketch.Section,
  Scene3D.Sketch.NoteShow, Scene3D.Sketch.Plot, Scene3D.Sketch.PlotFiles,
  Scene3D.Sketch.Outlines, Scene3D.Sketch.Dxf, Scene3D.Sketch.Storage,
  Scene3D.Sketch.Images, Scene3D.Sketch.FilmFiles;

var
  Failures, Checks: Integer;
  CurrentTest, Folder: string;
  M: TSketchModel;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if Condition then Exit;
  Inc(Failures);
  WriteLn('FAILED ', CurrentTest, ': ', What);
end;

procedure CheckNear(Expected, Actual, Tolerance: Double; const What: string);
begin
  Check(Abs(Expected - Actual) <= Tolerance,
    Format('%s: expected %.6g, got %.6g', [What, Expected, Actual]));
end;

procedure CheckInt(Expected, Actual: Integer; const What: string);
begin
  Check(Expected = Actual, Format('%s: expected %d, got %d', [What, Expected, Actual]));
end;

procedure WriteText(const FileName, Text: string);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    if Text <> '' then Stream.WriteBuffer(Text[1], Length(Text));
  finally
    Stream.Free;
  end;
end;

function ReadText(const FileName: string): string;
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmOpenRead);
  try
    SetLength(Result, Stream.Size);
    if Result <> '' then Stream.ReadBuffer(Result[1], Length(Result));
  finally
    Stream.Free;
  end;
end;

{ Left half red, right half blue, with the upper row green }
function SmallPicture: TBytes;
var
  Bitmap: TBitmap;
begin
  Bitmap := TBitmap.Create;
  try
    Bitmap.PixelFormat := pf32bit;
    Bitmap.SetSize(4, 4);
    Bitmap.Canvas.Brush.Color := clRed;
    Bitmap.Canvas.FillRect(Rect(0, 0, 2, 4));
    Bitmap.Canvas.Brush.Color := clBlue;
    Bitmap.Canvas.FillRect(Rect(2, 0, 4, 4));
    Bitmap.Canvas.Brush.Color := clLime;
    Bitmap.Canvas.FillRect(Rect(0, 0, 4, 1));
    Result := PngOf(Bitmap, False);
  finally
    Bitmap.Free;
  end;
end;

{ What is seen of a model: how much space is inside, and the sums of its faces by material }
type
  TMeasure = record
    Volume: Double;
    Box: TBox3;
    { For the materials with a picture and without one }
    Pictured, Plain: Double;
    { The sum of the places in the picture at all corners of faces }
    Across, Up: Double;
  end;

function MeasureOf(Model: TSketchModel): TMeasure;
var
  Scene: TMeshScene;
  All: TFlatParts;
  I, J, K, L: Integer;
  P: array[0..2] of TVector3;
  Size: Double;
  Known: TRowFinder;
  Normal: TVector3;
  IsNew: Boolean;
begin
  { However a face is cut into triangles, it has the same corners. }
  Known := TRowFinder.Create(6);
  Result := Default(TMeasure);
  Result.Box.Clear;
  Scene := TakeMeshes(Model);
  All := FlatParts(Scene);
  for I := 0 to High(All) do
    for J := 0 to High(Scene.Parts[All[I].Part].Groups) do
      with Scene.Parts[All[I].Part].Groups[J] do
        for K := 0 to Count div 3 - 1 do
        begin
          for L := 0 to 2 do
          begin
            P[L] := PlacePoint(All[I].World, Corners[K * 3 + L].Point);
            Result.Box.Include(P[L]);
          end;
          Size := Dot3(P[0], Cross3(P[1], P[2])) / 6;
          if PlaceSize(All[I].World) < 0 then Size := -Size;
          Result.Volume := Result.Volume + Size / 1e9;
          Size := Length3(Cross3(Sub3(P[1], P[0]), Sub3(P[2], P[0]))) / 2e6;
          if Scene.Materials[Material].Image = nil then
            Result.Plain := Result.Plain + Size
          else
          begin
            Result.Pictured := Result.Pictured + Size;
            for L := 0 to 2 do
            begin
              Normal := PlaceNormal(All[I].World, Corners[K * 3 + L].Normal);
              Known.Add([Round(P[L].X * 10), Round(P[L].Y * 10), Round(P[L].Z * 10),
                Round(Normal.X * 100), Round(Normal.Y * 100), Round(Normal.Z * 100)], IsNew);
              if not IsNew then Continue;
              { It begins again with every whole number. }
              Result.Across := Result.Across + Abs(Cos(Corners[K * 3 + L].Across * Pi));
              Result.Up := Result.Up + Abs(Cos(Corners[K * 3 + L].Up * Pi));
            end;
          end;
        end;
  Known.Free;
end;

procedure CheckSame(const A, B: TMeasure; Colored: Boolean; const What: string);
begin
  CheckNear(A.Volume, B.Volume, Abs(A.Volume) * 1e-5 + 1e-9, What + ': the space inside');
  CheckNear(0, Length3(Sub3(A.Box.Min, B.Box.Min)), 0.01, What + ': the lower corner');
  CheckNear(0, Length3(Sub3(A.Box.Max, B.Box.Max)), 0.01, What + ': the upper corner');
  if not Colored then Exit;
  CheckNear(A.Plain, B.Plain, A.Plain * 1e-4, What + ': faces with a color');
  CheckNear(A.Pictured, B.Pictured, A.Pictured * 1e-4, What + ': faces with a picture');
end;

function CountSoft(const Content: TSketchContent): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Content.Edges) do
    if Content.Edges[I].Soft then Inc(Result);
end;

{ A wall with a window, a round column as a component that is there three times, one of them
  mirrored and turned, and a group with a group inside }
procedure MakeHouse;
var
  Material: TSketchMaterial;
  I, Wall, Glass, Brick: Integer;
  Circle: array of TVector3;
  Content, Inner: TSketchContent;
  Place: TPlace3;
begin
  M.Clear;
  M.BeginChange;
  M.DrawPath([Vector3(0, 0, 0), Vector3(4000, 0, 0), Vector3(4000, 0, 3000),
    Vector3(0, 0, 3000)], True, False);
  M.DrawPath([Vector3(1000, 0, 1000), Vector3(2000, 0, 1000), Vector3(2000, 0, 2000),
    Vector3(1000, 0, 2000)], True, False);
  M.EndChange;
  M.BeginChange;
  M.EraseFace(1);
  M.EndChange;
  M.BeginChange;
  M.PushPull(0, -200);
  M.EndChange;
  Material := Default(TSketchMaterial);
  Material.Name := '붉은 벽돌';
  Material.Color := $4060C0;
  Material.Opacity := 1;
  Material.Image := SmallPicture;
  Material.Width := 700;
  Material.Height := 300;
  M.BeginChange;
  Brick := M.AddMaterial(Material);
  Material.Name := 'Glass & "more"';
  Material.Color := $FFC080;
  Material.Opacity := 0.5;
  Material.Image := nil;
  Glass := M.AddMaterial(Material);
  Material.Name := 'Paint';
  Material.Color := $2080E0;
  Material.Opacity := 1;
  Wall := M.AddMaterial(Material);
  for I := 0 to M.NumFaces - 1 do
    if Abs(M.Faces[I].Normal.Y) > 0.5 then
      M.PaintFace(I, Brick, False)
    else if I mod 2 = 0 then
      M.PaintFace(I, Wall, False);
  M.EndChange;
  { The column }
  Circle := nil;
  SetLength(Circle, 24);
  for I := 0 to 23 do
    Circle[I] := Vector3(5000 + 300 * Cos(I * Pi / 12), 1000 + 300 * Sin(I * Pi / 12), 0);
  M.BeginChange;
  M.DrawPath(Circle, True, True);
  M.EndChange;
  M.BeginChange;
  M.PushPull(M.NumFaces - 1, 2500);
  M.EndChange;
  M.SelectNone;
  M.SelectFace(M.NumFaces - 1, True);
  M.SelectConnected;
  M.BeginChange;
  M.MakePart(False, 'Column');
  M.CopySelected(Vector3(2000, 0, 0));
  M.CopySelected(Vector3(0, 3000, 0));
  M.ScaleSelected(Vector3(7000, 4000, 0), Vector3(-1, 1, 1.5));
  M.RotateSelected(Vector3(7000, 4000, 0), Vector3(1, 0, 0), 0.3);
  M.PaintSelected(Glass, False);
  M.EndChange;
  { A small box in a box }
  Content := M.PartContent(0);
  Inner := Default(TSketchContent);
  Inner.Points := TVectors.Create(Vector3(0, 0, 0), Vector3(500, 0, 0), Vector3(0, 400, 0),
    Vector3(0, 0, 300));
  SetLength(Inner.Edges, 6);
  SetLength(Inner.Faces, 4);
  for I := 0 to 5 do
  begin
    Inner.Edges[I].A := StrToInt(Copy('000112', I + 1, 1));
    Inner.Edges[I].B := StrToInt(Copy('123233', I + 1, 1));
  end;
  for I := 0 to 3 do
  begin
    SetLength(Inner.Faces[I].Loops, 1);
    case I of
      0: Inner.Faces[I].Loops[0] := TIndexes.Create(0, 2, 1);
      1: Inner.Faces[I].Loops[0] := TIndexes.Create(0, 1, 3);
      2: Inner.Faces[I].Loops[0] := TIndexes.Create(0, 3, 2);
      3: Inner.Faces[I].Loops[0] := TIndexes.Create(1, 2, 3);
    end;
    with Inner.Faces[I] do
      Normal := Normalize3(Cross3(Sub3(Inner.Points[Loops[0][1]], Inner.Points[Loops[0][0]]),
        Sub3(Inner.Points[Loops[0][2]], Inner.Points[Loops[0][0]])));
  end;
  Inner.Faces[3].Paint.Back := Wall;
  M.BeginChange;
  M.SelectNone;
  Place := NoPlace3;
  Place.Origin := Vector3(-2000, 500, 100);
  M.AddPlaced(True, 'Corner', Inner, Place);
  M.DrawPath([Vector3(-3000, 0, 0), Vector3(-1000, 0, 0), Vector3(-1000, 1500, 0),
    Vector3(-3000, 1500, 0)], True, False);
  for I := 0 to M.NumFaces - 1 do
    if M.FaceVectors(I)[0].X < -900 then M.SelectFace(I, True);
  M.MakePart(True, 'Box "with" a corner');
  M.EndChange;
  M.SelectNone;
end;

procedure TestRoundTrip;
const
  Kinds: array[0..3] of string = ('.stl', '.obj', '.glb', '.dae');
var
  Before, After: TMeasure;
  I, J, Soft, Faces: Integer;
  Other: TSketchModel;
  Content: TSketchContent;
  FileName: string;
  Options: TExportOptions;
begin
  CurrentTest := 'Round trip';
  MakeHouse;
  Before := MeasureOf(M);
  { The wall, the columns, and the small corner }
  CheckNear((4 * 3 - 1) * 0.2 + 12 * Sin(Pi / 12) * 0.09 * 2.5 * 3.5 + 0.01, Before.Volume,
    1e-6, 'the house itself');
  Check((Before.Plain > 1) and (Before.Pictured > 20), 'it has colors and a picture');
  for I := 0 to High(Kinds) do
  begin
    FileName := Folder + '집 1' + Kinds[I];
    ExportModel(M, FileName);
    Other := TSketchModel.Create;
    try
      Other.BeginChange;
      J := ImportModel(Other, FileName, DefaultImport);
      Other.EndChange;
      CheckInt(0, J, Kinds[I] + ': one part');
      Check(Other.Places[0].Selected, Kinds[I] + ': which is selected');
      Check(Other.Parts[Other.Places[0].Part].Name = '집 1', Kinds[I] + ': with its name');
      After := MeasureOf(Other);
      CheckSame(Before, After, I > 0, Kinds[I]);
      if I > 0 then
      begin
        CheckNear(Before.Across, After.Across, 1e-3, Kinds[I] + ': the picture lies there');
        CheckNear(Before.Up, After.Up, 1e-3, Kinds[I] + ': also upward');
        J := Other.FindMaterial('붉은_벽돌') + Other.FindMaterial('붉은 벽돌');
        Check(J > 0, Kinds[I] + ': the name of a material');
        if J > 0 then
        begin
          CheckNear(700, Other.Materials[J].Width, 0.5, Kinds[I] + ': how wide a brick is');
          CheckNear(300, Other.Materials[J].Height, 0.5, Kinds[I] + ': and how high');
        end;
        J := Other.FindMaterial('Glass_&_"more"') + Other.FindMaterial('Glass & "more"');
        Check(J > 0, Kinds[I] + ': another name');
        if J > 0 then
        begin
          CheckNear(0.5, Other.Materials[J].Opacity, 1e-6, Kinds[I] + ': glass');
          CheckInt($FFC080, Other.Materials[J].Color, Kinds[I] + ': its color');
        end;
      end;
      { Faces with a hole and round surfaces are what they were. }
      Soft := 0;
      Faces := 0;
      for J := 0 to Other.NumParts - 1 do
      begin
        Content := Other.Parts[J].Content;
        Inc(Soft, CountSoft(Content));
        Inc(Faces, Length(Content.Faces));
      end;
      if I >= 2 then
      begin
        { Glass and the plain column are two meshes. }
        CheckInt(48, Soft, Kinds[I] + ': soft edges');
        CheckInt(10 + 2 * 26 + 5, Faces, Kinds[I] + ': faces');
      end
      else
      begin
        CheckInt(72, Soft, Kinds[I] + ': soft edges');
        CheckInt(10 + 3 * 26 + 5, Faces, Kinds[I] + ': faces');
      end;
    finally
      Other.Free;
    end;
  end;

  CurrentTest := 'Options';
  for I := 0 to 1 do
  begin
    FileName := Folder + 'inches' + Kinds[1 + I * 2];
    Options := DefaultExport(FileName);
    Options.UnitSize := 25.4;
    Options.YUp := not Options.YUp;
    ExportModel(M, FileName, Options);
    Check(KnowsUnit(FileName), 'the file tells its unit');
    Other := TSketchModel.Create;
    try
      ImportModel(Other, FileName, DefaultImport);
      CheckSame(Before, MeasureOf(Other), True, 'in inches, ' + ExtractFileExt(FileName));
    finally
      Other.Free;
    end;
  end;
  Check(not KnowsUnit(Folder + '집 1.stl'), 'a file for printers does not');
  M.SelectNone;
  M.SelectPlace(1, True);
  Options := DefaultExport('.stl');
  Options.OnlySelected := True;
  ExportModel(M, Folder + 'one.stl', Options);
  Other := TSketchModel.Create;
  try
    ImportModel(Other, Folder + 'one.stl', DefaultImport);
    CheckNear(12 * Sin(Pi / 12) * 0.09 * 2.5, MeasureOf(Other).Volume, 1e-6,
      'only what is selected');
  finally
    Other.Free;
  end;
  M.SelectNone;
  try
    ExportModel(M, Folder + 'none.stl', Options);
    Check(False, 'nothing to write');
  except
    on ESketchError do Check(True, '');
  end;
  try
    ExportModel(M, Folder + 'missing/none.stl');
    Check(False, 'no such folder');
  except
    on ESketchError do Check(True, '');
  end;
  ExportModel(M, Folder + 'house.dxf');
  Check(Pos('3DFACE', ReadText(Folder + 'house.dxf')) > 0, 'faces for a CAD program');
end;

procedure TestForeign;
const
  Cube = 'v 0 0 0'#13#10'v 1 0 0'#13#10'v 1 1 0'#13#10'v 0 1 0'#13#10 +
    'v 0 0 1'#13#10'v 1 0 1'#13#10'v 1 1 1'#13#10'v 0 1 1'#13#10 +
    'f 4 3 2 1'#13#10'f 5 6 7 8'#13#10'f 1 2 6 5'#13#10'f -7 -6 \'#13#10' -2 -3'#13#10 +
    'f 3/1 4/1 8/1 7/1'#13#10'f 4//1 1//1 5//1 8//1'#13#10;
var
  Options: TImportOptions;
  I: Integer;

  procedure Take(const Name: string);
  begin
    M.Clear;
    M.BeginChange;
    ImportModel(M, Folder + Name, Options);
    M.EndChange;
  end;

  procedure Refuse(const Name, Text: string);
  begin
    WriteText(Folder + Name, Text);
    try
      ReadModel(Folder + Name, Options);
      Check(False, Name + ' is broken');
    except
      on ESketchError do Check(True, '');
    end;
  end;

begin
  CurrentTest := 'Foreign';
  Options := DefaultImport;
  WriteText(Folder + 'cube.obj', Cube);
  Check(not KnowsUnit(Folder + 'cube.obj'), 'nobody knows how large it is');
  Options.UnitSize := 1000;
  Options.UpAxis := uaZ;
  Take('cube.obj');
  CheckNear(1, MeasureOf(M).Volume, 1e-9, 'a cube of a meter');
  CheckInt(6, Length(M.PartContent(0).Faces), 'its sides');
  M.Undo;
  Check((M.NumPlaces = 0) and (M.NumParts = 0), 'undone');

  { Two separate squares that touch at a point, and a square ring }
  WriteText(Folder + 'flat.obj', 'v 0 0 0'#10'v 1 0 0'#10'v 1 1 0'#10'v 0 1 0'#10 +
    'v 2 1 0'#10'v 2 2 0'#10'v 1 2 0'#10'f 1 2 3'#10'f 1 3 4'#10'f 3 5 6 7'#10);
  Take('flat.obj');
  CheckInt(2, Length(M.PartContent(0).Faces), 'two squares');
  WriteText(Folder + 'ring.obj', 'v 0 0 0'#10'v 3 0 0'#10'v 3 3 0'#10'v 0 3 0'#10 +
    'v 1 1 0'#10'v 2 1 0'#10'v 2 2 0'#10'v 1 2 0'#10 +
    'f 1 2 6 5'#10'f 2 3 7 6'#10'f 3 4 8 7'#10'f 4 1 5 8'#10);
  Take('ring.obj');
  CheckInt(1, Length(M.PartContent(0).Faces), 'a ring is one face');
  CheckInt(2, Length(M.PartContent(0).Faces[0].Loops), 'with a hole');
  Options.Merge := False;
  Take('ring.obj');
  CheckInt(4, Length(M.PartContent(0).Faces), 'or four without joining');
  Options.Merge := True;
  { A point in the middle of a side goes away, a corner that is bent becomes triangles. }
  WriteText(Folder + 'side.obj', 'v 0 0 0'#10'v 1 0 0'#10'v 2 0 0'#10'v 2 1 0'#10 +
    'v 0 1 0'#10'f 1 2 5'#10'f 2 3 4 5'#10);
  Take('side.obj');
  CheckInt(4, Length(M.PartContent(0).Points), 'four corners are left');
  WriteText(Folder + 'bent.obj', 'v 0 0 0'#10'v 1 0 0'#10'v 1 1 0.5'#10'v 0 1 0'#10 +
    'f 1 2 3 4'#10);
  Take('bent.obj');
  CheckInt(2, Length(M.PartContent(0).Faces), 'a face that is bent');

  { The same with text for printers, and its unit }
  WriteText(Folder + 'text.stl', 'solid x'#10'facet normal 0 0 1'#10'outer loop'#10 +
    'vertex 0 0 0'#10'vertex 1e1 0 0'#10'vertex 0 10 0'#10'endloop'#10'endfacet'#10 +
    'endsolid x'#10);
  Options := DefaultImport;
  Options.UnitSize := 10;
  Take('text.stl');
  CheckNear(100, MeasureOf(M).Box.Max.X, 1e-6, 'centimeters');

  { One that has the triangle in the text and is moved and turned }
  WriteText(Folder + 'one.gltf', '{"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":' +
    '[0,1]}],"nodes":[{"mesh":0,"translation":[1,2,3]},{"mesh":0,"scale":[2,2,2],' +
    '"rotation":[0,0.70710678,0,0.70710678]}],"meshes":[{"primitives":[{"attributes":' +
    '{"POSITION":0}}]}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,' +
    '"type":"VEC3"}],"bufferViews":[{"buffer":0,"byteLength":36}],"buffers":[{"byteLength":' +
    '36,"uri":"data:application/octet-stream;base64,' +
    'AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAAAAgD8AAAAA"}]}');
  Options := DefaultImport;
  Take('one.gltf');
  CheckInt(1, M.NumPlaces, 'one thing');
  I := M.Places[0].Part;
  CheckInt(2, Length(M.Parts[I].Content.Places), 'with two in it');
  Check(not M.Parts[M.Parts[I].Content.Places[0].Part].IsGroup, 'which are the same');
  { X, Y and Z of the file are X, Z and -Y here. The second one looks along -Z of the file. }
  CheckNear(2000, MeasureOf(M).Box.Max.Y, 0.01, 'turned');
  CheckNear(-3000, MeasureOf(M).Box.Min.Y, 0.01, 'moved to the front');
  CheckNear(3000, MeasureOf(M).Box.Max.Z, 0.01, 'and up');

  Refuse('empty.obj', '');
  Refuse('points.obj', 'v 0 0 0'#10'v 1 0 0'#10'v 1 1 0'#10);
  Refuse('wrong.obj', 'v 0 0 0'#10'v 1 0 0'#10'v 1 1 0'#10'f 1 2 9'#10);
  Refuse('text.obj', 'v a b c'#10'f 1 1 1');
  Refuse('short.stl', 'solid');
  Refuse('no.gltf', '{"asset":1');
  Refuse('list.gltf', '[1, 2]');
  Refuse('far.gltf', '{"scenes":[{"nodes":[7]}],"nodes":[]}');
  Refuse('round.gltf', '{"scenes":[{"nodes":[0]}],"nodes":[{"children":[0]}]}');
  Refuse('no.dae', '<COLLADA><asset>');
  Refuse('other.dae', '<html></html>');
  Refuse('no.glb', 'glTF' + StringOfChar(#2, 40));
  Refuse('out.gltf', '{"buffers":[{"byteLength":3,"uri":"../secret"}]}');
end;

{ Pieces of good files that are cut or changed end with an answer, never with a crash. }
procedure TestBroken;
const
  Kinds: array[0..3] of string = ('.stl', '.obj', '.glb', '.dae');
var
  I, J, K, Good: Integer;
  Text, Changed: string;
begin
  CurrentTest := 'Broken';
  RandSeed := 7;
  Good := 0;
  MakeHouse;
  for I := 0 to High(Kinds) do
  begin
    ExportModel(M, Folder + 'whole' + Kinds[I]);
    Text := ReadText(Folder + 'whole' + Kinds[I]);
    for J := 1 to 60 do
    begin
      Changed := Text;
      if J mod 3 = 0 then
        SetLength(Changed, Random(Length(Text)))
      else
        for K := 1 to 1 + Random(4) do
          Changed[1 + Random(Length(Changed))] := AnsiChar(32 + Random(90));
      WriteText(Folder + 'broken' + Kinds[I], Changed);
      try
        ReadModel(Folder + 'broken' + Kinds[I], DefaultImport);
        Inc(Good);
      except
        on E: Exception do
          Check(E is ESketchError, Format('%s number %d: %s', [Kinds[I], J, E.Message]));
      end;
    end;
  end;
  Check(Good > 20, 'many of them still can be read');
end;

{ The numbers and tags of a model that is added to another one }
procedure TestAddModel;
var
  Other: TSketchModel;
  State: TSketchState;
  I, Columns, Materials: Integer;
begin
  CurrentTest := 'Add model';
  MakeHouse;
  M.BeginChange;
  M.SelectPlace(0, True);
  M.TagSelected(M.AddTag('Columns'));
  M.EndChange;
  State := M.Whole;
  Other := TSketchModel.Create;
  try
    Other.BeginChange;
    Other.AddTag('First');
    Other.DrawPath([Vector3(0, -5000, 0), Vector3(100, -5000, 0), Vector3(100, -4900, 0)],
      True, False);
    I := Other.AddModel('House', State);
    Other.EndChange;
    CheckInt(0, I, 'its place');
    CheckNear(MeasureOf(M).Volume, MeasureOf(Other).Volume, 1e-9, 'the space inside');
    CheckInt(2, Other.NumTags, 'tags');
    Columns := Other.Parts[Other.Places[0].Part].Content.Places[0].Tag;
    Check(Other.Tags[Columns].Name = 'Columns', 'a tag has another number');
    Materials := Other.NumMaterials;
    Other.BeginChange;
    Other.AddModel('House', State);
    Other.EndChange;
    CheckInt(Materials, Other.NumMaterials, 'the same materials are there once');
    CheckInt(2, Other.NumTags, 'and the tags');
    Other.Undo;
    CheckInt(1, Other.NumPlaces, 'undone');
    Other.Undo;
    CheckInt(0, Other.NumParts + Other.NumMaterials + Other.NumTags, 'all of it');
  finally
    Other.Free;
  end;
  CheckNear(MeasureOf(M).Volume, 3.0, 5, 'the first model is as it was');
end;

{ How long the lines of a kind are together }
function LengthOf(const Plot: TPlot; Kind: TPlotKind): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Plot.Lines) do
    if Plot.Lines[I].Kind = Kind then
      Result := Result + Sqrt(Sqr(Plot.Lines[I].X2 - Plot.Lines[I].X1) +
        Sqr(Plot.Lines[I].Y2 - Plot.Lines[I].Y1));
end;

function AllOf(const Plot: TPlot): Double;
begin
  Result := LengthOf(Plot, pkEdge) + LengthOf(Plot, pkOutline);
end;

procedure DrawBox(X, Y, Z, Width, Depth, Height: Double);
var
  I: Integer;
begin
  M.SelectNone;
  M.BeginChange;
  M.DrawPath([Vector3(X, Y, Z), Vector3(X + Width, Y, Z), Vector3(X + Width, Y + Depth, Z),
    Vector3(X, Y + Depth, Z)], True, False);
  M.EndChange;
  M.BeginChange;
  M.PushPull(M.NumFaces - 1, Height);
  M.EndChange;
  for I := 0 to M.NumFaces - 1 do
    if M.FaceVectors(I)[0].X >= X - 1 then M.SelectFace(I, True);
  M.BeginChange;
  M.MakePart(True, 'Box');
  M.EndChange;
  M.SelectNone;
end;

{ Dimensions whose texts lie beside their lines }
procedure TestLyingTexts;
var
  Camera: TCamera3D;
  Plot: TPlot;
  Page: TPageOptions;
  Size: TSketchSize;
  Other: TSketchModel;
  Lines: TStringList;
  Name: string;
begin
  CurrentTest := 'Lying texts';
  M.Clear;
  DrawBox(0, 0, 0, 1000, 1000, 1000);
  Size := Default(TSketchSize);
  Size.A := Vector3(1000, 1000, 0);
  Size.B := Vector3(1000, 0, 0);
  Size.Way := Vector3(300, 0, 0);
  Size.Text := '1000';
  Size.Ends := seNone;
  Size.Along := True;
  M.BeginChange;
  M.AddSize(Size);
  M.EndChange;
  Camera := TCamera3D.Create;
  Other := TSketchModel.Create;
  Lines := TStringList.Create;
  try
    Camera.SetViewSize(800, 600);
    Camera.Projection := pkParallel;
    Camera.SetStandardView(svTop);
    Page := DefaultPage;
    Page.Scale := 20;
    Plot := PlotForPage(M, Camera, Page);
    CheckInt(1, Length(Plot.Texts), 'it is there');
    CheckNear(90, Plot.Texts[0].Turn, 1e-3, 'it is read from below');
    Check(Plot.Texts[0].X - Plot.Texts[0].Height > 1300, 'right of the line');
    CheckNear(500, Plot.Texts[0].Y + Plot.Texts[0].Width / 2, 1, 'in its middle');
    Check(Plot.Right >= Plot.Texts[0].X, 'the page has room for it');
    Name := GetTempDir + 'lying-texts.svg';
    SavePlot(Plot, Name, Page);
    Lines.LoadFromFile(Name);
    DeleteFile(Name);
    Check(Pos('rotate(-90)', Lines.Text) > 0, 'turned in the file');
    { From below the picture is the other way around, but nobody reads backwards. }
    Camera.SetStandardView(svBottom);
    Plot := PlotForPage(M, Camera, Page);
    Check(SameValue(Abs(Plot.Texts[0].Turn), 90, 1e-3) and (Plot.Texts[0].Height > 0),
      'from below');
    Camera.SetStandardView(svFront);
    Check(PlotForPage(M, Camera, Page).Texts = nil, 'nothing to read from its end');
    Name := GetTempDir + 'lying-texts.ask';
    SaveSketch(M, Name);
    LoadSketch(Other, Name);
    DeleteFile(Name);
    Check(Other.Sizes[0].Along and (Other.Sizes[0].Ends = seNone), 'kept in a file');
    Size.Along := False;
    M.BeginChange;
    M.ChangeSize(0, Size);
    M.EndChange;
    Camera.SetStandardView(svTop);
    CheckNear(0, PlotForPage(M, Camera, Page).Texts[0].Turn, 1e-9, 'the usual one is level');
  finally
    Camera.Free;
    Other.Free;
    Lines.Free;
  end;
end;

procedure TestPlot;
var
  Camera: TCamera3D;
  Plot, Broken: TPlot;
  Style: TSketchStyle;
  Size: TSketchSize;
  Page: TPageOptions;
  I, Section: Integer;
  Stream: TFileStream;
  Drawing: Integer;
  Text: string;
begin
  CurrentTest := 'Plot';
  M.Clear;
  Camera := TCamera3D.Create;
  try
    Camera.SetViewSize(800, 600);
    Camera.Projection := pkParallel;
    Camera.SetStandardView(svTop);
    { A box, and a smaller and lower one that is half behind it when seen from the front }
    DrawBox(0, 0, 0, 1000, 1000, 1000);
    Plot := PlotModel(M, Camera);
    Check(Plot.IsTrue, 'it has a scale');
    CheckInt(4, Length(Plot.Lines), 'a box from above is a square');
    CheckNear(4000, AllOf(Plot), 0.1, 'as long as it is');
    DrawBox(1500, 2000, 0, 1000, 500, 600);
    M.BeginChange;
    M.SelectPlace(1, True);
    M.MoveSelected(Vector3(-1000, 0, 0));
    M.EndChange;
    M.SelectNone;
    Camera.SetStandardView(svFront);
    Plot := PlotModel(M, Camera);
    CheckNear(4000 + 500 * 2 + 600, AllOf(Plot), 0.1, 'half of the other box is hidden');
    CheckNear(1500, Plot.Right - Plot.Left, 0.01, 'how wide it is');
    CheckNear(1000, Plot.Top - Plot.Bottom, 0.01, 'how high it is');
    Style := M.Style;
    Style.XRay := True;
    M.Style := Style;
    CheckNear(4000 + 1000 * 2 + 600 * 2, AllOf(PlotModel(M, Camera)), 0.1,
      'all of it when one sees through');
    Style.XRay := False;
    M.Style := Style;
    Camera.SetStandardView(svIso);
    Plot := PlotModel(M, Camera);
    Check(Length(Plot.Lines) >= 9, 'from a corner');
    { Nine edges of a cube are seen there, all shorter by the same. }
    M.BeginChange;
    M.ErasePlace(1);
    M.EndChange;
    CheckNear(9000 * Sqrt(2 / 3), AllOf(PlotModel(M, Camera)), 0.1, 'a cube from a corner');
    CheckNear(6000 * Sqrt(2 / 3), LengthOf(PlotModel(M, Camera), pkOutline), 0.1,
      'six of them are around it');

    { Perspective: straight from the front, the face is as large as it is at the target. }
    Camera.Projection := pkPerspective;
    Camera.LookAt(Vector3(500, -5000, 500), Vector3(500, 0, 500));
    Plot := PlotModel(M, Camera);
    Check(not Plot.IsTrue, 'no scale with perspective');
    CheckNear(4000, AllOf(Plot), 0.1, 'only the front is seen');
    { Inside of the box it ends where the view ends. }
    Camera.LookAt(Vector3(500, 100, 500), Vector3(1000, 1000, 500));
    Plot := PlotModel(M, Camera);
    CheckInt(1, Length(Plot.Lines), 'one edge from the inside');
    CheckNear(Camera.Distance * 2 * Tan(DegToRad(35 / 2)), Plot.Top - Plot.Bottom, 0.1,
      'as high as the view');

    { A round column: two lines and an ellipse and a half }
    Camera.Projection := pkParallel;
    MakeHouse;
    Camera.SetStandardView(svFront);
    for I := M.NumPlaces - 1 downto 0 do
      if I <> 0 then
      begin
        M.BeginChange;
        M.ErasePlace(I);
        M.EndChange;
      end;
    M.BeginChange;
    M.SelectAll;
    M.SelectPlace(0, False);
    M.EraseSelected;
    M.EndChange;
    Plot := PlotModel(M, Camera);
    CheckNear(2 * 2500 + 2 * 600, AllOf(Plot), 0.1, 'a column from the front');

    { A section with a dimension }
    M.Clear;
    DrawBox(0, 0, 0, 1000, 1000, 1000);
    M.BeginChange;
    Section := M.AddSection(NewSection(Vector3(0, 0, 500), Vector3(0, 0, -1)));
    Size := Default(TSketchSize);
    Size.A := Vector3(0, 0, 0);
    Size.B := Vector3(1000, 0, 0);
    Size.Way := Vector3(0, -400, 0);
    M.AddSize(Size);
    M.EndChange;
    M.ActivateSection(Section);
    Camera.SetStandardView(svTop);
    Plot := PlotModel(M, Camera, 50);
    CheckNear(4000, LengthOf(Plot, pkCut), 0.1, 'what is cut');
    CheckInt(6, Length(Plot.Fill), 'it is filled');
    CheckInt(1, Length(Plot.Texts), 'the dimension has a text');
    if Plot.Texts <> nil then
    begin
      CheckNear(50, Plot.Texts[0].Height, 0.01, 'as large as it should be');
      Check(Plot.Texts[0].Text = '1000.0 mm', 'with the length');
    end;
    Camera.SetStandardView(svFront);
    CheckInt(0, Length(PlotModel(M, Camera, 50).Texts), 'not from where it is only a line');

    { Lines that are broken }
    Broken := Default(TPlot);
    SetLength(Broken.Lines, 2);
    Broken.Lines[0].X2 := 100;
    Broken.Lines[1].Y2 := 90;
    Broken.Lines[1].Kind := pkOutline;
    Broken.Lines[1].Pattern := lpDashDot;
    BreakLines(Broken, 2);
    CheckInt(1 + 4, Length(Broken.Lines), 'dash, dot, dash, dot');
    CheckNear(100, LengthOf(Broken, pkEdge), 1e-6, 'the whole line stays');
    CheckNear(24 + 2 + 24 + 2, LengthOf(Broken, pkOutline), 1e-6, 'without the gaps');
    CheckNear(50, Broken.Lines[3].Y1, 1e-6, 'after the gaps');

    { Files }
    CurrentTest := 'Plot files';
    CheckNear(50, RoundScale(43), 1e-9, 'a scale that people use');
    CheckNear(100, RoundScale(100), 1e-9, 'which it is already');
    CheckNear(2.5, RoundScale(2.1), 1e-9, 'a small one');
    CheckNear(200, RoundScale(101), 1e-6, 'a large one');
    Page := DefaultPage;
    CheckNear(Max(1000 / 277, (Plot.Top - Plot.Bottom) / 190), FittingScale(Plot, Page), 1e-6,
      'as large as the paper');
    Page.Scale := 5;
    Check(not FitsPage(Plot, Page), 'too large for the paper');
    Page.Scale := 10;
    Check(FitsPage(Plot, Page), 'and not too large');
    SavePlot(Plot, Folder + 'plan.pdf', Page);
    Text := ReadText(Folder + 'plan.pdf');
    Check((Pos('%PDF-1.4', Text) = 1) and (Pos('/MediaBox[0 0 841.89 595.276]', Text) > 0),
      'a page of A4');
    SavePlot(Plot, Folder + 'plan.svg', Page);
    Text := ReadText(Folder + 'plan.svg');
    Check((Pos('width="297mm"', Text) > 0) and (Pos('id="CUT"', Text) > 0) and
      (Pos('>1000.0 mm</text>', Text) > 0), 'a picture with text');
    Page.Width := 0;
    SavePlot(Plot, Folder + 'tight.svg', Page);
    Check(Pos('width="120mm"', ReadText(Folder + 'tight.svg')) > 0,
      'a page as large as the picture');
    Page.Scale := 0.1;
    try
      SavePlot(Plot, Folder + 'huge.pdf', Page);
      Check(False, 'too large for every printer');
    except
      on ESketchError do Check(True, '');
    end;
    SavePlot(Plot, Folder + 'plan.dxf', DefaultPage);
    { Our own reader takes it as a drawing to be traced. }
    Stream := TFileStream.Create(Folder + 'plan.dxf', fmOpenRead);
    try
      M.Clear;
      M.BeginChange;
      M.AddDrawing(ReadDxf(Stream));
      M.EndChange;
    finally
      Stream.Free;
    end;
    Drawing := M.NumDrawings - 1;
    CheckNear(Plot.Right - Plot.Left, M.Drawings[Drawing].Width, 1, 'the plan is as wide');
    M.Clear;
    try
      PlotModel(M, Camera);
      Check(False, 'nothing to draw');
    except
      on ESketchError do Check(True, '');
    end;
  finally
    Camera.Free;
  end;
end;

{ A slash rises to the right for someone who reads along the line, on both sides of it. }
procedure TestSlashes;
var
  Camera: TCamera3D;
  Box: TBox3;
  Notes: TNoteShow;
  Size: TSketchSize;
  Look: TSizeLook;
  Side, I, Found: Integer;
  AX, AY, BX, BY: Double;
begin
  CurrentTest := 'Slashes';
  Camera := TCamera3D.Create;
  Notes := TNoteShow.Create;
  try
    Camera.SetViewSize(800, 600);
    Box := Default(TBox3);
    Box.Include(Vector3(-300, -300, 0));
    Box.Include(Vector3(1300, 1300, 0));
    for Side := 0 to 3 do
    begin
      Size := Default(TSketchSize);
      Size.Ends := seSlash;
      if Side < 2 then
      begin
        Size.B := Vector3(1000, 0, 0);
        Size.Way := Vector3(0, 200 - 400 * Side, 0);
      end
      else
      begin
        Size.B := Vector3(0, 1000, 0);
        Size.Way := Vector3(1000 - 400 * Side, 0, 0);
      end;
      Camera.SetStandardView(svTop);
      Camera.ZoomExtents(Box);
      Look := Notes.LayOut(Camera, Size, M.Units);
      Found := 0;
      for I := 0 to High(Look.Lines) do
      begin
        if Look.Lines[I].Width <> 2 then Continue;
        Inc(Found);
        Check(Camera.Project(Look.Lines[I].A, AX, AY) and
          Camera.Project(Look.Lines[I].B, BX, BY), 'a slash is in the picture');
        { Down is more in the picture. A line going up is read from below. }
        Check(((BX - AX) * (BY - AY) < 0) = (Side < 2), 'the way it leans');
        CheckNear(7, Abs(BX - AX), 0.1, 'how wide it is');
      end;
      Check(Found = 2, 'a slash at both ends');
    end;
  finally
    Notes.Free;
    Camera.Free;
  end;
end;

{ A bar that goes over a picture, in every kind of film that can be made here }
procedure TestFilms;
const
  Pictures = 30;
var
  Ending, Path: string;
  Film: TFilmFile;
  Bitmap: TBitmap;
  I: Integer;
  Data: TBytes;

  procedure Paint(Place: Integer);
  begin
    Bitmap.Canvas.Brush.Color := clNavy;
    Bitmap.Canvas.FillRect(Rect(0, 0, Bitmap.Width, Bitmap.Height));
    Bitmap.Canvas.Brush.Color := clYellow;
    Bitmap.Canvas.FillRect(Rect(Place, 40, Place + 40, Bitmap.Height));
  end;

begin
  Check(FilmFileFor('a.doc') = nil, 'no film');
  Check(Length(FilmEndings) >= 3, 'some films');
  Bitmap := TBitmap.Create;
  try
    Bitmap.PixelFormat := pf32bit;
    { No multiple of 16 }
    Bitmap.SetSize(330, 186);
    for Ending in FilmEndings do
    begin
      Path := Folder + 'bar' + Ending;
      if FileExists(Path) then DeleteFile(Path);
      Film := FilmFileFor(Path).Create(Path, 330, 186, 10);
      try
        for I := 0 to Pictures - 1 do
        begin
          Paint(I * 10);
          Film.Add(Bitmap);
        end;
        Film.Finish;
        Check(Film.Count = Pictures, Ending + ': pictures');
      finally
        Film.Free;
      end;
      Check(not FileExists(Folder + 'bar.part' + Ending), Ending + ': nothing else');
      if FileExists(Path) then
      begin
        Data := ReadFile(Path);
        Check(Length(Data) > 3000, Format('%s: %d bytes', [Ending, Length(Data)]));
        if Ending = '.mp4' then
          Check((Data[4] = Ord('f')) and (Data[5] = Ord('t')) and (Data[6] = Ord('y')),
            'an .mp4 file');
      end
      else
        Check(FileExists(NumberedName(Path, 1)) and FileExists(NumberedName(Path, Pictures)),
          Ending + ': numbered');
      { Given up }
      Film := FilmFileFor(Path).Create(Folder + 'none' + Ending, 330, 186, 10);
      Film.Add(Bitmap);
      Film.Free;
      Check(not FileExists(Folder + 'none' + Ending) and
        not FileExists(Folder + 'none.part' + Ending) and
        not FileExists(NumberedName(Folder + 'none' + Ending, 1)), Ending + ': nothing is left');
    end;
    Film := FilmFileFor('a.avi').Create(Folder + 'none.avi', 100, 100, 10);
    try
      try
        Film.Add(Bitmap);
        Check(False, 'another size');
      except
        on ESketchError do Check(True, '');
      end;
    finally
      Film.Free;
    end;
    try
      FilmFileFor('a.avi').Create(Folder + 'no/folder/bar.avi', 330, 186, 10).Free;
      Check(False, 'a folder that is not there');
    except
      on ESketchError do Check(True, '');
    end;
  finally
    Bitmap.Free;
  end;
end;

begin
  Folder := IncludeTrailingPathDelimiter(GetTempDir) + Format('file-tests-%d/', [GetProcessID]);
  if ParamCount > 0 then Folder := IncludeTrailingPathDelimiter(ParamStr(1));
  ForceDirectories(Folder);
  M := TSketchModel.Create;
  TestRoundTrip;
  TestForeign;
  TestBroken;
  TestAddModel;
  TestLyingTexts;
  TestPlot;
  TestSlashes;
  TestFilms;
  M.Free;
  WriteLn(Format('File tests: %d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then Halt(1);
end.
