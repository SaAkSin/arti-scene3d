{ Tests of soft edges and of what is done with groups and components anywhere in a model. See
  tests/run.sh. }
program PartTests;

uses
  {$ifdef UNIX}cwstring, {$endif} SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model;

var
  Failures, Checks: Integer;
  CurrentTest: string;
  M: TSketchModel;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if Condition then Exit;
  Inc(Failures);
  WriteLn('FAILED ', CurrentTest, ': ', What);
end;

procedure CheckInt(Expected, Actual: Integer; const What: string);
begin
  Check(Expected = Actual, Format('%s: expected %d, got %d', [What, Expected, Actual]));
end;

procedure CheckText(const Expected, Actual, What: string);
begin
  Check(Expected = Actual, Format('%s: expected "%s", got "%s"', [What, Expected, Actual]));
end;

procedure CheckPoint(X, Y, Z: Double; const P: TVector3; const What: string);
begin
  Check(Length3(Sub3(P, Vector3(X, Y, Z))) < 1e-3,
    Format('%s: at %.3f, %.3f, %.3f', [What, P.X, P.Y, P.Z]));
end;

{ A box that stands at X, which is selected then }
procedure AddBox(X: Double);
begin
  M.BeginChange;
  M.SelectNone;
  M.DrawPath([Vector3(X, 0, 0), Vector3(X + 100, 0, 0), Vector3(X + 100, 100, 0),
    Vector3(X, 100, 0)], True, False);
  M.EndChange;
  M.BeginChange;
  M.PushPull(M.NumFaces - 1, 100);
  M.EndChange;
  M.SelectNone;
  M.SelectFace(M.NumFaces - 1, True);
  M.SelectConnected;
end;

{ Makes a part of what is selected, and tells its number }
function Pack(IsGroup: Boolean; const Name: string): Integer;
begin
  M.BeginChange;
  M.MakePart(IsGroup, Name);
  Result := M.NumPlaces - 1;
  if IsGroup then M.NamePlace(Result, Name);
  M.EndChange;
end;

{ The names of all that is in the model, in brackets after what holds it }
function Tree: string;

  function List(const Path: TIndexes): string;
  var
    Place: TSketchPlace;
    I: Integer;
    Inner: string;
  begin
    Result := '';
    I := 0;
    while M.FindPlace(Path + [I], Place) do
    begin
      if Result <> '' then Result := Result + ' ';
      if Place.Name <> '' then
        Result := Result + Place.Name
      else
        Result := Result + M.Parts[Place.Part].Name;
      if Place.Hidden then Result := Result + '-';
      if Place.Locked then Result := Result + '!';
      Inner := List(Path + [I]);
      if Inner <> '' then Result := Result + '(' + Inner + ')';
      Inc(I);
    end;
  end;

begin
  Result := List(nil);
end;

function SoftEdges(const Content: TSketchContent; Smooth: Boolean = False): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Content.Edges) do
    if Content.Edges[I].Soft and (Content.Edges[I].Smooth or not Smooth) then Inc(Result);
end;

procedure Soften(Angle: Double; Smooth: Boolean = True; Flat: Boolean = False);
var
  Softening: TSoftening;
begin
  Softening.Angle := Angle;
  Softening.Smooth := Smooth;
  Softening.Flat := Flat;
  M.BeginChange;
  M.SoftenSelected(Softening);
  M.EndChange;
end;

procedure TestSoftening;
var
  P: array of TVector3;
  I, Group: Integer;
begin
  CurrentTest := 'Softening';
  M.Clear;
  Check(not M.CanSoften, 'nothing is there');
  { A pipe with eight sides, which are no circle }
  P := nil;
  SetLength(P, 8);
  for I := 0 to 7 do
    P[I] := Vector3(100 * Cos(I * Pi / 4), 100 * Sin(I * Pi / 4), 0);
  M.BeginChange;
  M.DrawPath(P, True, False);
  M.EndChange;
  M.BeginChange;
  M.PushPull(0, 200);
  M.EndChange;
  M.SelectNone;
  Check(not M.CanSoften, 'nothing is selected');
  M.SelectAll;
  Check(M.CanSoften, 'all is selected');
  Soften(44);
  CheckInt(0, SoftEdges(M.Content), 'less than between its sides');
  Soften(45);
  CheckInt(8, SoftEdges(M.Content), 'its sides');
  CheckInt(8, SoftEdges(M.Content, True), 'which look round');
  CheckInt(24, M.NumEdges, 'all edges are there');
  Soften(45, False);
  CheckInt(8, SoftEdges(M.Content), 'they stay soft');
  CheckInt(0, SoftEdges(M.Content, True), 'but look flat');
  Soften(90);
  CheckInt(24, SoftEdges(M.Content), 'also at the ends');
  Soften(0);
  CheckInt(0, SoftEdges(M.Content), 'sharp again');
  M.Undo;
  CheckInt(24, SoftEdges(M.Content), 'one step');
  Soften(0);
  { Turned over, a face makes the same angle. }
  M.SelectNone;
  M.SelectFace(3, True);
  M.BeginChange;
  M.ReverseSelected;
  M.EndChange;
  M.SelectAll;
  Soften(45);
  CheckInt(8, SoftEdges(M.Content), 'with a face that looks inside');
  Soften(0);
  { Two sides, without the edge between them }
  M.SelectNone;
  for I := 0 to M.NumEdges - 1 do
    if (Length(M.FacesAt(I)) = 2) and (M.Edges[I].Curve = 0) and
      (Abs(M.Points[M.Edges[I].A].Z - M.Points[M.Edges[I].B].Z) > 1) then
    begin
      M.SelectFace(M.FacesAt(I)[0], True);
      M.SelectFace(M.FacesAt(I)[1], True);
      Break;
    end;
  Soften(60);
  CheckInt(1, SoftEdges(M.Content), 'the edge between two faces');

  { Faces in one plane }
  M.Clear;
  M.BeginChange;
  M.DrawPath([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 100, 0), Vector3(0, 100, 0)],
    True, False);
  M.DrawPath([Vector3(50, 0, 0), Vector3(50, 100, 0)], False, False);
  M.EndChange;
  M.SelectAll;
  Soften(90);
  CheckInt(0, SoftEdges(M.Content), 'one plane stays');
  Soften(1, True, True);
  CheckInt(1, SoftEdges(M.Content), 'and is soft when it should');

  { Groups }
  M.Clear;
  AddBox(0);
  Group := Pack(True, 'Box');
  M.BeginChange;
  M.CopySelected(Vector3(500, 0, 0));
  M.EndChange;
  CheckInt(M.Places[0].Part, M.Places[1].Part, 'two copies of a group');
  M.SelectNone;
  M.SelectPlace(Group, True);
  Soften(90);
  CheckInt(12, SoftEdges(M.Parts[M.Places[0].Part].Content), 'in the group');
  CheckInt(0, SoftEdges(M.Parts[M.Places[1].Part].Content), 'the copy stays');
  M.Undo;
  CheckInt(0, SoftEdges(M.Parts[M.Places[0].Part].Content), 'taken back');
  M.SelectAll;
  Soften(90);
  CheckInt(M.Places[0].Part, M.Places[1].Part, 'both together are still one');
  CheckInt(12, SoftEdges(M.Parts[M.Places[1].Part].Content), 'and both are soft');
  M.SelectAll;
  M.BeginChange;
  M.LockSelected(True);
  M.EndChange;
  Check(not M.CanSoften, 'not what is locked');
  Soften(0);
  CheckInt(12, SoftEdges(M.Parts[M.Places[1].Part].Content), 'locked');

  { A group with a group in it }
  M.Clear;
  AddBox(0);
  Pack(True, 'Inner');
  Pack(True, 'Outer');
  M.BeginChange;
  M.CopySelected(Vector3(500, 0, 0));
  M.EndChange;
  Soften(90);
  CheckInt(12, SoftEdges(M.Parts[M.Parts[M.Places[1].Part].Content.Places[0].Part].Content),
    'deeper');
  CheckInt(0, SoftEdges(M.Parts[M.Parts[M.Places[0].Part].Content.Places[0].Part].Content),
    'but not in the copy');
end;

{ Room(Table(Leg)) Chair Chair, and the chairs are a component }
procedure Furnish;
begin
  M.Clear;
  AddBox(0);
  Pack(True, 'Leg');
  Pack(True, 'Table');
  Pack(True, 'Room');
  AddBox(1000);
  Pack(False, 'Chair');
  M.BeginChange;
  M.CopySelected(Vector3(1000, 0, 0));
  M.EndChange;
  M.SelectNone;
end;

procedure TestTree;
var
  Place: TSketchPlace;
  Moved: TIndexLists;
  Number: Integer;
begin
  CurrentTest := 'Tree';
  Furnish;
  CheckText('Room(Table(Leg)) Chair Chair', Tree, 'as it was made');
  Check(not M.FindPlace(nil, Place) and not M.FindPlace([0, 1], Place) and
    not M.FindPlace([3], Place), 'nothing there');
  Check(M.GoInto([0, 0]), 'goes in');
  CheckInt(2, M.NumOpen, 'two are open');
  CheckText('Room(Table(Leg)) Chair Chair', Tree, 'the same while something is open');
  M.SelectPlace(0, True);
  Check(M.NameAt([1], 'Stool'), 'another name');
  CheckText('Room(Table(Leg)) Stool Stool', Tree, 'for all of a component');
  CheckInt(2, M.NumOpen, 'they are still open');
  Check(M.Places[0].Selected, 'and the same is selected');
  Check(M.NameAt([0, 0], 'Desk'), 'what is open itself');
  CheckText('Room(Desk(Leg)) Stool Stool', Tree, 'has another name');
  Check(not M.NameAt([0, 0], 'Desk'), 'nothing new');
  M.Undo;
  CheckInt(2, M.NumOpen, 'still open after Undo');
  M.Undo;
  CheckText('Room(Table(Leg)) Chair Chair', Tree, 'both taken back');
  M.Redo;
  CheckText('Room(Table(Leg)) Stool Stool', Tree, 'and done again');
  M.Undo;
  Check(M.HideAt([[0, 0], [1]], True), 'hides');
  CheckText('Room(Table-(Leg)) Chair- Chair', Tree, 'one of the chairs');
  Check(M.HideAt([[0, 0], [1]], False), 'shows');
  Check(M.LockAt([[0]], True), 'locks');
  Check(not M.HideAt([[0, 0]], True) and not M.NameAt([0, 0, 0], 'X') and
    not M.LockAt([[0, 0]], True), 'nothing in it changes');
  CheckText('Room!(Table(Leg)) Chair Chair', Tree, 'locked');
  Check(M.LockAt([[0]], False), 'and not any more');
  Check(M.GoInto(nil), 'goes out');
  CheckInt(0, M.NumOpen, 'nothing is open');

  { The world stays as it is. }
  Check(M.MoveInto([[1]], [0, 0], Moved), 'a chair goes to the table');
  CheckText('Room(Table(Leg Chair)) Chair', Tree, 'there it is');
  CheckInt(1, Length(Moved), 'one path');
  Check((Length(Moved[0]) = 3) and (Moved[0][2] = 1), 'to its place');
  Check(M.GoInto([0, 0]), 'opens the table');
  CheckPoint(1000, 0, 0, M.Places[1].Place.Origin, 'where it was');
  Check(M.MoveInto([[0, 0, 0]], [0], Moved), 'the leg goes out');
  CheckText('Room(Table(Chair) Leg) Chair', Tree, 'to the room');
  CheckInt(2, M.NumOpen, 'the table is open');
  CheckInt(1, M.NumPlaces, 'without the leg');
  Check(M.MoveInto([[0]], nil, Moved) = False, 'it is there already');
  Check(M.MoveInto([[1], [0, 1]], [0, 0], Moved), 'two at once');
  CheckText('Room(Table(Chair Chair Leg))', Tree, 'from two places');
  Check(M.Places[1].Selected and M.Places[2].Selected and not M.Places[0].Selected,
    'they are selected');
  CheckPoint(2000, 0, 0, M.Places[1].Place.Origin, 'the second chair');
  Check(M.MoveInto([[0]], [0, 0], Moved) = False, 'not into itself');
  Check(M.MoveInto([[0, 0]], [0, 0, 1], Moved) = False, 'nor deeper');
  Check(M.MoveInto([[0, 0], [0, 0, 1]], nil, Moved), 'one in the other');
  CheckText('Room Table(Chair Chair Leg)', Tree, 'goes along');
  CheckInt(1, M.NumOpen, 'what went away is not open');
  M.Undo;
  M.Undo;
  CheckText('Room(Table(Chair) Leg) Chair', Tree, 'taken back');

  { Copies of a group become different, those of a component do not. }
  Furnish;
  M.SelectPlace(0, True);
  M.BeginChange;
  M.CopySelected(Vector3(0, 1000, 0));
  M.EndChange;
  Number := M.NumPlaces - 1;
  CheckInt(3, Number, 'a second room');
  Check(M.NameAt([3, 0, 0], 'Foot'), 'names in the copy');
  CheckText('Room(Table(Leg)) Chair Chair Room(Table(Foot))', Tree, 'only there');
  Check(M.MoveInto([[0]], [1], Moved), 'a room into a chair');
  CheckText('Chair(Room(Table(Leg))) Chair(Room(Table(Leg))) Room(Table(Foot))', Tree,
    'and so into both');
  Check(M.GoInto([1]), 'the second chair');
  CheckPoint(1000, 0, 0, M.Places[0].Place.Origin, 'beside the second one');
  Check(not M.MoveInto([[0]], [1, 0], Moved), 'a component is not in itself');
  Check(M.MoveInto([[0, 0], [1, 0]], [2], Moved), 'the same one told twice');
  CheckText('Chair Chair Room(Table(Foot) Room(Table(Leg)))', Tree, 'goes once');
end;

procedure TestComponents;
var
  Edges, Faces, Chair, Room: Integer;
begin
  CurrentTest := 'Components';
  Furnish;
  Chair := M.Places[1].Part;
  Room := M.Places[0].Part;
  CheckInt(2, M.CountPlaces(Chair), 'two chairs');
  M.CountPart(Room, Edges, Faces);
  CheckInt(12, Edges, 'with what is inside');
  CheckInt(6, Faces, 'the faces, too');
  M.SelectPlacesOf(Chair);
  Check(not M.Places[0].Selected and M.Places[1].Selected and M.Places[2].Selected,
    'all chairs');
  M.BeginChange;
  CheckInt(2, M.ReplaceSelected(Room), 'other ones instead');
  M.EndChange;
  CheckInt(3, M.CountPlaces(Room), 'three rooms');
  CheckInt(0, M.CountPlaces(Chair), 'no chair');
  M.Undo;
  M.GoInto([1]);
  Check(not M.CanPut(Chair) and M.CanPut(Room), 'not into itself');
end;

begin
  M := TSketchModel.Create;
  TestSoftening;
  TestTree;
  TestComponents;
  M.Free;
  WriteLn(Format('Part tests: %d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then Halt(1);
end.
