{ A model as triangles, as the files of other programs want it. The parts stay parts that are
  placed, so that a file can have a thing once that is there a hundred times. What is hidden
  is left out, and so are guides, dimensions and drawings. }
unit Scene3D.Sketch.Mesh;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, Vcl.Graphics, Vcl.Imaging.pngimage, Scene3D.Geometry,
  Scene3D.Sketch.Model;

type
  TMeshCorner = record
    Point, Normal: TVector3;
    { The place in the picture of the material, which is 1 wide and high. Its first row is at
      the top, where Up is 1. }
    Across, Up: Double;
  end;
  TMeshCorners = array of TMeshCorner;

  { Triangles with the same material, against the clock when seen from the front }
  TMeshGroup = record
    { The number in the list of materials }
    Material: Integer;
    Corners: TMeshCorners;
    Count: Integer;
  end;

  TMeshNode = record
    Name: string;
    Part: Integer;
    Place: TPlace3;
  end;

  TMeshPart = record
    Name: string;
    Groups: array of TMeshGroup;
    Nodes: array of TMeshNode;
    { Two points for each edge that is seen }
    Lines: TVectors;
  end;

  TMeshMaterial = record
    { There are no two with the same name. }
    Name: string;
    { Red, green and blue, from the lowest byte }
    Color: LongWord;
    Opacity: Double;
    { The file of a picture that is PNG or JPG, or nil }
    Image: TBytes;
    { Such as ".png" }
    ImageKind: string;
  end;

  TMeshScene = record
    { The first one is the model itself. }
    Parts: array of TMeshPart;
    { The first one is for faces without a material. }
    Materials: array of TMeshMaterial;
  end;

  { Something of a scene that is placed nowhere inside of something else }
  TFlatPart = record
    Name: string;
    Part: Integer;
    World: TPlace3;
  end;
  TFlatParts = array of TFlatPart;

  { Tells which rows of numbers were there before }
  TRowFinder = class
  private
    FSize, FCount: Integer;
    FRows: array of Double;
    { The last row for each hash and the one before each row, or -1 }
    FHeads, FNext: TIndexes;
    procedure Grow;
    function HashOf(Row: PDouble): Integer;
  public
    { Size is how many numbers a row has. }
    constructor Create(Size: Integer);
    { The number of the row from 0. IsNew tells that it is the first one like this. }
    function Add(const Row: array of Double; out IsNew: Boolean): Integer;
    property Count: Integer read FCount;
  end;

{ With OnlySelected it is only what is selected. A face is shown from its front, but one that
  has only a material at its back shows that. Raises ESketchError when there is no face. }
function TakeMeshes(Model: TSketchModel; OnlySelected: Boolean = False): TMeshScene;
{ Every part with triangles or lines as often as it is there, with its place in the world }
function FlatParts(const Scene: TMeshScene): TFlatParts;
function MeshTriangles(const Scene: TMeshScene): Integer;
{ A picture as a file with PNG, with its transparent parts }
function PngOf(Bitmap: TBitmap; HasAlpha: Boolean): TBytes;

implementation

uses
  Scene3D.Sketch.Images, Scene3D.Sketch.Show, Scene3D.Sketch.Normals;

type
  TMeshTaker = class
  private
    FModel: TSketchModel;
    FState: TSketchState;
    FOnlySelected: Boolean;
    FScene: TMeshScene;
    { Which part of the model with which material each part of the scene is }
    FKeys: array of record
      Part, Base: Integer;
    end;
    procedure AddContent(Index: Integer; const Content: TSketchContent; Base: Integer;
      IsTop: Boolean);
    procedure AddMaterials;
    function PartFor(Part, Base: Integer): Integer;
  public
    constructor Create(Model: TSketchModel; OnlySelected: Boolean);
  end;

{ TRowFinder }

constructor TRowFinder.Create(Size: Integer);
begin
  inherited Create;
  FSize := Size;
  Grow;
end;

{$push}{$Q-}{$R-}
function TRowFinder.HashOf(Row: PDouble): Integer;
var
  I: Integer;
  Bits: QWord;
  Sum: LongWord;
begin
  Sum := 17;
  for I := 1 to FSize do
  begin
    Bits := PQWord(Row)^;
    Sum := (Sum xor LongWord(Bits) xor LongWord(Bits shr 32)) * 16777619;
    Sum := Sum xor (Sum shr 15);
    Inc(Row);
  end;
  Result := Sum and LongWord(High(FHeads));
end;
{$pop}

procedure TRowFinder.Grow;
var
  I, Hash: Integer;
begin
  SetLength(FNext, Max(256, Length(FNext) * 2));
  SetLength(FRows, Length(FNext) * FSize);
  FHeads := nil;
  { Always a power of two }
  SetLength(FHeads, Length(FNext));
  for I := 0 to High(FHeads) do
    FHeads[I] := -1;
  for I := 0 to FCount - 1 do
  begin
    Hash := HashOf(@FRows[I * FSize]);
    FNext[I] := FHeads[Hash];
    FHeads[Hash] := I;
  end;
end;

function TRowFinder.Add(const Row: array of Double; out IsNew: Boolean): Integer;
var
  I, Hash: Integer;
begin
  if FCount = Length(FNext) then Grow;
  for I := 0 to FSize - 1 do
    { There is a zero with a sign, too. }
    if Row[I] = 0 then
      FRows[FCount * FSize + I] := 0
    else
      FRows[FCount * FSize + I] := Row[I];
  Hash := HashOf(@FRows[FCount * FSize]);
  Result := FHeads[Hash];
  while Result >= 0 do
  begin
    if CompareMem(@FRows[Result * FSize], @FRows[FCount * FSize], FSize * SizeOf(Double)) then
    begin
      IsNew := False;
      Exit;
    end;
    Result := FNext[Result];
  end;
  IsNew := True;
  Result := FCount;
  FNext[Result] := FHeads[Hash];
  FHeads[Hash] := Result;
  Inc(FCount);
end;

function PngOf(Bitmap: TBitmap; HasAlpha: Boolean): TBytes;
var
  Png: TPngImage;
  Stream: TBytesStream;
begin
  if HasAlpha then
    Bitmap.AlphaFormat := afDefined
  else
    Bitmap.AlphaFormat := afIgnored;
  Png := TPngImage.Create;
  Stream := TBytesStream.Create;
  try
    Png.Assign(Bitmap);
    Png.SaveToStream(Stream);
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
    Png.Free;
  end;
end;

constructor TMeshTaker.Create(Model: TSketchModel; OnlySelected: Boolean);
var
  Content: TSketchContent;
begin
  inherited Create;
  FModel := Model;
  FOnlySelected := OnlySelected;
  FState := Model.Whole;
  AddMaterials;
  SetLength(FScene.Parts, 1);
  SetLength(FKeys, 1);
  FKeys[0].Part := -1;
  if OnlySelected then
    { What is selected is in the open part, which is as it lies in the world. }
    Content := Model.Content
  else
  begin
    Content := Default(TSketchContent);
    Content.Points := FState.Points;
    Content.Edges := FState.Edges;
    Content.Faces := FState.Faces;
    Content.Places := FState.Places;
  end;
  AddContent(0, Content, 0, True);
end;

procedure TMeshTaker.AddMaterials;
var
  I: Integer;
  Bitmap: TBitmap;
  HasAlpha: Boolean;
begin
  SetLength(FScene.Materials, Length(FState.Materials) + 1);
  FScene.Materials[0].Name := 'Default';
  while FModel.FindMaterial(FScene.Materials[0].Name) > 0 do
    FScene.Materials[0].Name := FScene.Materials[0].Name + '_';
  FScene.Materials[0].Color := FModel.Style.FrontColor;
  FScene.Materials[0].Opacity := 1;
  for I := 1 to High(FScene.Materials) do
    with FState.Materials[I - 1] do
    begin
      FScene.Materials[I].Name := Name;
      FScene.Materials[I].Color := Color;
      FScene.Materials[I].Opacity := Opacity;
      if Image = nil then Continue;
      if (Recolor = rcNone) and (Length(Image) > 1) and (Image[0] in [$89, $FF]) then
      begin
        FScene.Materials[I].Image := Image;
        if Image[0] = $FF then
          FScene.Materials[I].ImageKind := '.jpg'
        else
          FScene.Materials[I].ImageKind := '.png';
        Continue;
      end;
      { One that cannot be read leaves the color of the material. }
      try
        Bitmap := DecodeTexture(Image, HasAlpha);
      except
        on ESketchError do Continue;
      end;
      try
        RecolorPicture(Bitmap, Color, Recolor);
        FScene.Materials[I].Image := PngOf(Bitmap, HasAlpha);
        FScene.Materials[I].ImageKind := '.png';
      finally
        Bitmap.Free;
      end;
    end;
end;

function TMeshTaker.PartFor(Part, Base: Integer): Integer;
var
  I: Integer;
begin
  for I := 1 to High(FKeys) do
    if (FKeys[I].Part = Part) and (FKeys[I].Base = Base) then Exit(I);
  Result := Length(FKeys);
  SetLength(FKeys, Result + 1);
  FKeys[Result].Part := Part;
  FKeys[Result].Base := Base;
  SetLength(FScene.Parts, Result + 1);
  FScene.Parts[Result].Name := FState.Parts[Part].Name;
  AddContent(Result, FState.Parts[Part].Content, Base, False);
end;

procedure TMeshTaker.AddContent(Index: Integer; const Content: TSketchContent;
  Base: Integer; IsTop: Boolean);
var
  { The group for each material, or -1 }
  Groups: TIndexes;
  First, Corners, T: TIndexes;
  Normals: TVectors;
  Map: TTextureMap;
  I, J, K, N, Material, Group, Part, Inner: Integer;
  AtBack: Boolean;
  Corner: TMeshCorner;
  Depth: Double;
begin
  SetLength(Groups, Length(FScene.Materials));
  for I := 0 to High(Groups) do
    Groups[I] := -1;
  Normals := RoundNormals(Content, FacesOfEdges(Content), First);
  Corners := nil;
  SetLength(Corners, Length(Content.Points));
  for I := 0 to High(Content.Faces) do
    with Content.Faces[I] do
    begin
      if Dead or Hidden or Paint.Off or (IsTop and FOnlySelected and not Selected) then
        Continue;
      T := CutFace(Content, I);
      if T = nil then Continue;
      if Normals <> nil then
      begin
        N := First[I];
        for J := 0 to High(Loops) do
          for K := 0 to High(Loops[J]) do
          begin
            Corners[Loops[J][K]] := N;
            Inc(N);
          end;
      end;
      Material := Paint.Front;
      Map := Paint.FrontMap;
      AtBack := (Material = 0) and (Base = 0) and (Paint.Back > 0);
      if AtBack then
      begin
        Material := Paint.Back;
        Map := Paint.BackMap;
      end;
      if Material = 0 then
      begin
        Material := Base;
        Map := nil;
      end;
      if FScene.Materials[Material].Image = nil then
        Map := nil
      else if Map = nil then
        Map := PlainMap(Scale3(Normal, IfThen(AtBack, -1, 1)), FState.Materials[Material - 1]);
      Group := Groups[Material];
      if Group < 0 then
      begin
        Group := Length(FScene.Parts[Index].Groups);
        Groups[Material] := Group;
        SetLength(FScene.Parts[Index].Groups, Group + 1);
        FScene.Parts[Index].Groups[Group].Material := Material;
      end;
      for J := 0 to High(T) do
      begin
        Corner.Point := Content.Points[T[J]];
        if Normals <> nil then
          Corner.Normal := Normals[Corners[T[J]]]
        else
          Corner.Normal := Normal;
        Corner.Across := 0;
        Corner.Up := 0;
        if Map <> nil then
          with Corner, Corner.Point do
          begin
            Depth := Map[8] * X + Map[9] * Y + Map[10] * Z + Map[11];
            if Abs(Depth) < 1e-12 then Depth := 1;
            Across := (Map[0] * X + Map[1] * Y + Map[2] * Z + Map[3]) / Depth;
            Up := (Map[4] * X + Map[5] * Y + Map[6] * Z + Map[7]) / Depth;
          end;
        with FScene.Parts[Index].Groups[Group] do
        begin
          if Count = Length(Corners) then
            SetLength(Corners, Count * 2 + 48);
          Corners[Count] := Corner;
          Inc(Count);
        end;
      end;
    end;
  N := 0;
  SetLength(FScene.Parts[Index].Lines, Length(Content.Edges) * 2);
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
      if not (Dead or Hidden or Off or Soft or
        (IsTop and FOnlySelected and not Selected)) then
      begin
        FScene.Parts[Index].Lines[N] := Content.Points[A];
        FScene.Parts[Index].Lines[N + 1] := Content.Points[B];
        Inc(N, 2);
      end;
  SetLength(FScene.Parts[Index].Lines, N);
  for I := 0 to High(Content.Places) do
  begin
    if Content.Places[I].Dead or Content.Places[I].Hidden or Content.Places[I].Off or
      (IsTop and FOnlySelected and not Content.Places[I].Selected) then Continue;
    Inner := Content.Places[I].Paint;
    if Inner = 0 then Inner := Base;
    Part := PartFor(Content.Places[I].Part, Inner);
    if (FScene.Parts[Part].Groups = nil) and (FScene.Parts[Part].Nodes = nil) and
      (FScene.Parts[Part].Lines = nil) then Continue;
    N := Length(FScene.Parts[Index].Nodes);
    SetLength(FScene.Parts[Index].Nodes, N + 1);
    FScene.Parts[Index].Nodes[N].Part := Part;
    FScene.Parts[Index].Nodes[N].Place := Content.Places[I].Place;
    FScene.Parts[Index].Nodes[N].Name := Content.Places[I].Name;
    if Content.Places[I].Name = '' then
      FScene.Parts[Index].Nodes[N].Name := FScene.Parts[Part].Name;
  end;
end;

function TakeMeshes(Model: TSketchModel; OnlySelected: Boolean): TMeshScene;
var
  Taker: TMeshTaker;
begin
  Taker := TMeshTaker.Create(Model, OnlySelected);
  try
    Result := Taker.FScene;
  finally
    Taker.Free;
  end;
  if MeshTriangles(Result) = 0 then
    raise ESketchError.Create('내보낼 면이 없습니다.');
end;

function FlatParts(const Scene: TMeshScene): TFlatParts;
var
  Count: Integer;

  procedure Add(Part: Integer; const World: TPlace3; const Name: string);
  var
    I: Integer;
  begin
    if (Scene.Parts[Part].Groups <> nil) or (Scene.Parts[Part].Lines <> nil) then
    begin
      if Count = Length(Result) then
        SetLength(Result, Count * 2 + 16);
      Result[Count].Name := Name;
      Result[Count].Part := Part;
      Result[Count].World := World;
      Inc(Count);
    end;
    for I := 0 to High(Scene.Parts[Part].Nodes) do
      with Scene.Parts[Part].Nodes[I] do
        Add(Part, PlaceInside(World, Place), Name);
  end;

begin
  Result := nil;
  Count := 0;
  if Scene.Parts <> nil then
    Add(0, NoPlace3, 'Model');
  SetLength(Result, Count);
end;

function MeshTriangles(const Scene: TMeshScene): Integer;
var
  All: TFlatParts;
  I, J: Integer;
begin
  Result := 0;
  All := FlatParts(Scene);
  for I := 0 to High(All) do
    for J := 0 to High(Scene.Parts[All[I].Part].Groups) do
      Inc(Result, Scene.Parts[All[I].Part].Groups[J].Count div 3);
end;

end.
