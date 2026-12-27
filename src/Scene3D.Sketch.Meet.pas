{ Draws edges where faces go through each other, as "Intersect Faces" of SketchUp does. }
unit Scene3D.Sketch.Meet;

{$mode delphi}{$H+}

interface

uses
  Scene3D.Geometry, Scene3D.Sketch.Model;

type
  { What the selected faces are cut with. mrModel is everything that is seen, mrContext only
    what is in the open part, and mrSelection what is selected, too. }
  TMeetRule = (mrModel, mrContext, mrSelection);

{ Between BeginChange and EndChange. What is in parts cuts and is cut, but the new edges are
  beside it, in what is worked on. The answer tells how many edges there are more. }
function MeetSelected(Model: TSketchModel; Rule: TMeetRule): Integer;

implementation

uses
  Scene3D.Sketch.Ground, Scene3D.Sketch.Solid;

type
  TMeetPart = record
    Faces: TMeetFaces;
    { A part, or -1 for the faces beside the parts }
    Place: Integer;
    { Of something around the open part }
    IsOutside: Boolean;
    Selected: Boolean;
  end;

{ What is loose there and what is in each part }
procedure Collect(Model: TSketchModel; const Content: TSketchContent; Open: Integer;
  IsOutside: Boolean; var Parts: TArray<TMeetPart>);
var
  I: Integer;

  procedure Add(const Faces: TSketchContent; Place: Integer; Selected: Boolean);
  begin
    if Faces.Faces = nil then Exit;
    SetLength(Parts, Length(Parts) + 1);
    Parts[High(Parts)].Faces := FacesToMeet(Faces);
    Parts[High(Parts)].Faces.Whole := IsOutside or (Place >= 0);
    Parts[High(Parts)].Place := Place;
    Parts[High(Parts)].IsOutside := IsOutside;
    Parts[High(Parts)].Selected := Selected and not IsOutside;
  end;

begin
  Add(Content, -1, True);
  for I := 0 to High(Content.Places) do
    if (I <> Open) and Model.IsShown(Content.Places[I]) then
      Add(WholePlace(Model, Content.Places[I]), I, Content.Places[I].Selected);
end;

procedure SkipFaces(var Part: TMeetPart; const Faces: TSketchFaces; OnlySelected: Boolean);
var
  I: Integer;
begin
  for I := 0 to High(Part.Faces.Skip) do
    Part.Faces.Skip[I] := Faces[I].Dead or Faces[I].Paint.Off or Faces[I].Hidden or
      OnlySelected and (Part.Place < 0) and not Faces[I].Selected;
end;

function MeetSelected(Model: TSketchModel; Rule: TMeetRule): Integer;
var
  Parts: TArray<TMeetPart>;
  First, Second: TMeetPart;
  I, J: Integer;
  Before: TSketchState;
  Loose: TSketchContent;
begin
  Parts := nil;
  { The new edges change what is there now. }
  Before := Model.Copy;
  Loose := Model.Content;
  Loose.Points := Before.Points;
  Loose.Edges := Before.Edges;
  Loose.Faces := Before.Faces;
  Loose.Places := Before.Places;
  Collect(Model, Loose, -1, False, Parts);
  if Rule = mrModel then
    for I := 0 to Model.NumOpen - 1 do
      Collect(Model, Model.OpenPartAt(I).Outer, Model.OpenPartAt(I).Index, True, Parts);
  Result := Model.NumEdges;
  for I := 0 to High(Parts) do
  begin
    if not Parts[I].Selected then Continue;
    for J := 0 to High(Parts) do
    begin
      { Two that are both selected meet once, and nothing in a part meets itself. }
      if (J = I) and (Parts[I].Place >= 0) then Continue;
      if (J < I) and Parts[J].Selected and (Parts[J].Place >= 0) then Continue;
      if (Rule = mrSelection) and not Parts[J].Selected then Continue;
      First := Parts[I];
      First.Faces.Skip := nil;
      SetLength(First.Faces.Skip, Length(First.Faces.Content.Faces));
      SkipFaces(First, First.Faces.Content.Faces, True);
      Second := Parts[J];
      Second.Faces.Skip := nil;
      SetLength(Second.Faces.Skip, Length(Second.Faces.Content.Faces));
      SkipFaces(Second, Second.Faces.Content.Faces, Rule = mrSelection);
      MeetFaces(Model, First.Faces, Second.Faces);
    end;
  end;
  Model.SplitFaces;
  Result := Model.NumEdges - Result;
end;

end.
