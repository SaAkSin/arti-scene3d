{ Finds the path that a face follows: what the user has selected, the outline of another face,
  or the edges that lead from the face to the mouse. }
unit Scene3D.Sketch.Path;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Model;

type
  { paSplit is one that divides. }
  TPathAnswer = (paNone, paFound, paSplit);

  { Edges, one after the other, that begin at a point }
  TEdgeWay = record
    Start: Integer;
    Edges: TIndexes;
  end;

{ The selected edges, or the outline of the selected faces when there are none. The face that
  is to follow the path does not count when it is selected too. }
function SelectedPath(Model: TSketchModel; Face: Integer; out Path: TSketchPath): TPathAnswer;
{ The outline of another face }
function OutlinePath(Model: TSketchModel; Face: Integer): TSketchPath;
{ Lets the way end with this edge. It goes back when the edge is part of it, and otherwise on
  by the shortest way. False, and no change, when nothing leads there. }
function LeadTo(Model: TSketchModel; Face, Edge: Integer; var Way: TEdgeWay): Boolean;
{ The path along a way that ends at Tip, a place on its last edge. Reach is how close to the
  end of the edge counts as there. }
function PathOf(Model: TSketchModel; const Way: TEdgeWay; const Tip: TVector3;
  Reach: Double): TSketchPath;

implementation

const
  SamePlane = 0.005;

procedure Append(var List: TIndexes; Value: Integer);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := Value;
end;

function Has(const List: TIndexes; Value: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(List) do
    if List[I] = Value then Exit(True);
end;

function MiddleOf(Model: TSketchModel; Face: Integer): TVector3;
var
  P: TVectors;
  I: Integer;
begin
  P := Model.FaceVectors(Face);
  Result := Vector3(0, 0, 0);
  for I := 0 to High(P) do
    Result := Add3(Result, Scale3(P[I], 1 / Length(P)));
end;

function OutlinePath(Model: TSketchModel; Face: Integer): TSketchPath;
var
  Loop: TIndexes;
  I, Edge: Integer;
begin
  Result := Default(TSketchPath);
  Result.Closed := True;
  Result.Points := Model.FaceVectors(Face);
  Loop := Model.Faces[Face].Loops[0];
  for I := 0 to High(Loop) do
  begin
    Edge := Model.EdgeBetween(Loop[I], Loop[(I + 1) mod Length(Loop)]);
    if Edge < 0 then
      Append(Result.Curves, 0)
    else
      Append(Result.Curves, Model.Edges[Edge].Curve);
  end;
end;

function SelectedPath(Model: TSketchModel; Face: Integer; out Path: TSketchPath): TPathAnswer;
var
  { How many ends a point has, two of its edges, and the group that it belongs to }
  Count: TIndexes;
  Beside: array[0..1] of TIndexes;
  Groups, Used: TIndexes;
  Around: TIndexLists;
  Middle: TVector3;
  I, J, N, First, Point, Last: Integer;
  Distance, Best: Double;

  function GroupOf(P: Integer): Integer;
  begin
    while Groups[P] <> P do
      P := Groups[P];
    Result := P;
  end;

begin
  Path := Default(TSketchPath);
  Used := nil;
  Around := Model.AllFacesAt;
  for I := 0 to Model.NumEdges - 1 do
    if Model.Edges[I].Selected and
      not (Model.Faces[Face].Selected and Has(Around[I], Face)) then
      Append(Used, I);
  if Used = nil then
    for I := 0 to Model.NumEdges - 1 do
    begin
      N := 0;
      for J := 0 to High(Around[I]) do
        if (Around[I][J] <> Face) and Model.Faces[Around[I][J]].Selected then Inc(N);
      if N = 1 then Append(Used, I);
    end;
  if Used = nil then Exit(paNone);

  Count := nil;
  Groups := nil;
  SetLength(Count, Model.NumPoints);
  SetLength(Groups, Model.NumPoints);
  SetLength(Beside[0], Model.NumPoints);
  SetLength(Beside[1], Model.NumPoints);
  for I := 0 to High(Groups) do
  begin
    Count[I] := 0;
    Groups[I] := I;
  end;
  for I := 0 to High(Used) do
    for J := 0 to 1 do
    begin
      Point := Model.Edges[Used[I]].A;
      if J = 1 then Point := Model.Edges[Used[I]].B;
      if Count[Point] < 2 then Beside[Count[Point]][Point] := Used[I];
      Inc(Count[Point]);
      if J = 1 then Groups[GroupOf(Point)] := GroupOf(Model.Edges[Used[I]].A);
    end;

  { Of several paths the nearest one counts. }
  Middle := MiddleOf(Model, Face);
  Best := MaxDouble;
  First := -1;
  for I := 0 to High(Count) do
  begin
    if Count[I] = 0 then Continue;
    Distance := Length3(Sub3(Model.Points[I], Middle));
    if Distance >= Best then Continue;
    Best := Distance;
    First := I;
  end;
  N := GroupOf(First);
  for I := 0 to High(Count) do
    if (Count[I] > 0) and (GroupOf(I) = N) then
    begin
      if Count[I] > 2 then Exit(paSplit);
      if Count[I] = 1 then First := I;
    end;

  Path.Closed := Count[First] = 2;
  Point := First;
  Last := -1;
  repeat
    SetLength(Path.Points, Length(Path.Points) + 1);
    Path.Points[High(Path.Points)] := Model.Points[Point];
    I := Beside[0][Point];
    if I = Last then
    begin
      if Count[Point] < 2 then Break;
      I := Beside[1][Point];
    end;
    Append(Path.Curves, Model.Edges[I].Curve);
    Last := I;
    Point := Model.Edges[I].A + Model.Edges[I].B - Point;
  until Point = First;
  Result := paFound;
end;

{ The point where a way ends }
function EndOf(Model: TSketchModel; const Way: TEdgeWay): Integer;
var
  I: Integer;
begin
  Result := Way.Start;
  for I := 0 to High(Way.Edges) do
    Result := Model.Edges[Way.Edges[I]].A + Model.Edges[Way.Edges[I]].B - Result;
end;

function LeadTo(Model: TSketchModel; Face, Edge: Integer; var Way: TEdgeWay): Boolean;
var
  Leaving: TIndexLists;
  Costs: array of Double;
  From, Queue: TIndexes;
  Middle, Normal: TVector3;
  I: Integer;

  function InPlane(Point: Integer): Boolean;
  begin
    Result := Abs(Dot3(Sub3(Model.Points[Point], Middle), Normal)) <= SamePlane;
  end;

  { Such an edge does not lead away from the face. }
  function IsBeside(E: Integer): Boolean;
  begin
    Result := InPlane(Model.Edges[E].A) and InPlane(Model.Edges[E].B);
  end;

  function Search(Start: Integer; const Before: TIndexes): Boolean;
  var
    Closed: array of Boolean;
    J, E, P, Q, Place: Integer;
    Cost: Double;
    Found: TIndexes;
  begin
    Result := False;
    if (Before = nil) and IsBeside(Edge) then Exit;
    Closed := nil;
    SetLength(Closed, Model.NumPoints);
    for J := 0 to High(Costs) do
    begin
      Costs[J] := MaxDouble;
      From[J] := -1;
      Closed[J] := False;
    end;
    { It does not cross itself. }
    P := Way.Start;
    for J := 0 to High(Before) do
    begin
      P := Model.Edges[Before[J]].A + Model.Edges[Before[J]].B - P;
      Closed[P] := True;
    end;
    Costs[Start] := 0;
    Queue := nil;
    Append(Queue, Start);
    Place := 0;
    while Place < Length(Queue) do
    begin
      P := Queue[Place];
      Inc(Place);
      { Back at its beginning a way has come to its end. }
      if (Before <> nil) and (P = Way.Start) then Continue;
      for J := 0 to High(Leaving[P]) do
      begin
        E := Leaving[P][J];
        if (E = Edge) or ((Before = nil) and (P = Start) and IsBeside(E)) then Continue;
        Q := Model.Edges[E].A + Model.Edges[E].B - P;
        if Closed[Q] then Continue;
        Cost := Costs[P] + Model.EdgeLength(E);
        if Cost >= Costs[Q] - 1e-9 then Continue;
        Costs[Q] := Cost;
        From[Q] := E;
        Append(Queue, Q);
      end;
    end;
    P := Model.Edges[Edge].A;
    Q := Model.Edges[Edge].B;
    if (Costs[Q] < Costs[P]) or Closed[P] and (P <> Start) then P := Q;
    if Costs[P] = MaxDouble then Exit;
    Q := Model.Edges[Edge].A + Model.Edges[Edge].B - P;
    if Closed[Q] then Exit;
    if (Before <> nil) and (P = Way.Start) then Exit;
    Found := nil;
    Append(Found, Edge);
    while P <> Start do
    begin
      Insert(From[P], Found, 0);
      P := Model.Edges[From[P]].A + Model.Edges[From[P]].B - P;
    end;
    if Before = nil then Way.Start := Start;
    Way.Edges := Concat(Before, Found);
    Result := True;
  end;

  { The nearest point of an edge that leads away from the face }
  function FindStart: Integer;
  var
    J, K, P: Integer;
    Distance, Best: Double;
  begin
    Result := -1;
    Best := MaxDouble;
    for J := 0 to Model.NumEdges - 1 do
    begin
      if Model.Edges[J].Dead or IsBeside(J) then Continue;
      for K := 0 to 1 do
      begin
        P := Model.Edges[J].A;
        if K = 1 then P := Model.Edges[J].B;
        if not InPlane(P) then Continue;
        Distance := Length3(Sub3(Model.Points[P], Middle));
        if Distance >= Best then Continue;
        Best := Distance;
        Result := P;
      end;
    end;
  end;

begin
  for I := 0 to High(Way.Edges) do
    if Way.Edges[I] = Edge then
    begin
      SetLength(Way.Edges, I + 1);
      Exit(True);
    end;
  Middle := MiddleOf(Model, Face);
  Normal := Model.Faces[Face].Normal;
  Leaving := nil;
  From := nil;
  SetLength(Leaving, Model.NumPoints);
  SetLength(Costs, Model.NumPoints);
  SetLength(From, Model.NumPoints);
  for I := 0 to Model.NumEdges - 1 do
    if not Model.Edges[I].Dead then
    begin
      Append(Leaving[Model.Edges[I].A], I);
      Append(Leaving[Model.Edges[I].B], I);
    end;
  Result := False;
  if Way.Edges <> nil then
    Result := Search(EndOf(Model, Way), Way.Edges);
  if Result then Exit;
  I := FindStart;
  if I >= 0 then
    Result := Search(I, nil);
end;

function PathOf(Model: TSketchModel; const Way: TEdgeWay; const Tip: TVector3;
  Reach: Double): TSketchPath;
var
  I, Point: Integer;
begin
  Result := Default(TSketchPath);
  if Way.Edges = nil then Exit;
  SetLength(Result.Points, Length(Way.Edges) + 1);
  Point := Way.Start;
  Result.Points[0] := Model.Points[Point];
  for I := 0 to High(Way.Edges) do
  begin
    Point := Model.Edges[Way.Edges[I]].A + Model.Edges[Way.Edges[I]].B - Point;
    Result.Points[I + 1] := Model.Points[Point];
    Append(Result.Curves, Model.Edges[Way.Edges[I]].Curve);
  end;
  if Length3(Sub3(Tip, Result.Points[High(Result.Points)])) > Max(Reach, SamePoint) then
    Result.Points[High(Result.Points)] := Tip
  else if (Point = Way.Start) and (Length(Way.Edges) > 2) then
  begin
    Result.Closed := True;
    SetLength(Result.Points, High(Result.Points));
  end;
end;

end.
