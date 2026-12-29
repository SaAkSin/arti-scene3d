{ Tests of the control that builds models, as a program uses it that has nothing but a form.
  Build with VCL_HEADLESS defined; see tests/run.sh.
  Usage: ModelerTests <directory for pictures> }
program ModelerTests;

uses
  {$ifdef UNIX}cwstring, {$endif} Types, SysUtils, Classes, Math, System.UITypes, Vcl.Backend,
  Vcl.Backend.Headless, Vcl.Graphics, Vcl.Controls, Vcl.StdCtrls, Vcl.Forms, Vcl.Imaging.pngimage,
  Scene3D.Geometry, Scene3D.Painter, Scene3D.View, Scene3D.Walk, Scene3D.Sketch.Model,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Solid, Scene3D.Sketch.Look, Scene3D.Sketch.Show,
  Scene3D.Sketch.Section, Scene3D.Sketch.Letters, Scene3D.Sketch.Images, Scene3D.Sketch.Terrain,
  Scene3D.Sketch.Notes, Scene3D.Sketch.Units, Scene3D.Sketch.Modeler,
  Scene3D.Sketch.Strokes, Scene3D.Sketch.PlotFiles, Scene3D.Sketch.Print,
  Scene3D.Sketch.TagList, Scene3D.Sketch.Texture, Scene3D.Sketch.Tour,
  Scene3D.Sketch.Film, Scene3D.Sketch.FilmFiles, Vcl.Printers,
  Scene3D.Sketch.Match, Scene3D.Sketch.PhotoMatch, Scene3D.Sketch.Report,
  Scene3D.Sketch.Templates, Scene3D.Sketch.Hatch, Scene3D.Sketch.HatchFiles, Scene3D.Sketch.HatchList, Scene3D.Sketch.Outline,
  Scene3D.Sketch.PartList, Scene3D.Sketch.Storage, Scene3D.Sketch.Autosave, Scene3D.Sketch.Drawing,
  Scene3D.Sketch.Along, Scene3D.Sketch.Documents, Scene3D.Sketch.DocumentTabs, OffscreenScene;

type
  TWatcher = class
    Changes: Integer;
    { What the user picks as the color of a tag }
    Color: TColor;
    { What the user writes, or nothing to cancel }
    Text: string;
    procedure Changed(Sender: TObject);
    function PickColor(Sender: TObject; Tag: Integer; var Value: TColor): Boolean;
    function Write(var Value: string): Boolean;
  end;

var
  Failures, Checks: Integer;
  Form: TForm;
  Modeler: TSketchModeler;
  CanDraw: Boolean;

procedure TWatcher.Changed(Sender: TObject);
begin
  Inc(Changes);
end;

function TWatcher.PickColor(Sender: TObject; Tag: Integer; var Value: TColor): Boolean;
begin
  Inc(Changes);
  Result := Color <> clNone;
  if Result then Value := Color;
end;

function TWatcher.Write(var Value: string): Boolean;
begin
  Inc(Changes);
  Result := Text <> '';
  if Result then Value := Text;
end;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if Condition then Exit;
  Inc(Failures);
  WriteLn('FAILED ', What);
end;

procedure CheckNear(Expected, Actual, Tolerance: Double; const What: string);
begin
  Check(Abs(Expected - Actual) <= Tolerance,
    Format('%s: expected %.6g, got %.6g', [What, Expected, Actual]));
end;

procedure SavePicture(const Name: string);
var
  Bitmap: TBitmap;
  Png: TPngImage;
begin
  if not CanDraw then Exit;
  Bitmap := TBitmap.Create;
  Png := TPngImage.Create;
  try
    Check(Modeler.CopyTo(Bitmap), 'draws ' + Name + ' ' + Modeler.Error);
    Png.Assign(Bitmap);
    Png.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1)) + Name + '.png');
  finally
    Png.Free;
    Bitmap.Free;
  end;
end;

{ With Quickly, it only waits when it would be a double click otherwise. }
procedure ClickAt(X, Y, Z: Double; Quickly: Boolean = False; Keys: TShiftState = []);
const
  LastX: Double = 0;
  LastY: Double = 0;
var
  PX, PY: Double;
  Host: TWidgetHost;
begin
  Check(Modeler.Camera.Project(Vector3(X, Y, Z), PX, PY), 'a point is in front');
  if Quickly and (Max(Abs(PX - LastX), Abs(PY - LastY)) < 8) then
    Sleep(500);
  LastX := PX;
  LastY := PY;
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Host.MouseMove(Keys, Round(PX), Round(PY));
  Host.MouseDown(mbLeft, Keys + [ssLeft], Round(PX), Round(PY));
  Host.MouseUp(mbLeft, Keys, Round(PX), Round(PY));
  { Two of them are no double click. }
  if not Quickly then
    Sleep(500);
end;

procedure Enter(const Text: string);
var
  I: Integer;
  Ch: Char;
begin
  for I := 1 to Length(Text) do
  begin
    Ch := Text[I];
    (Modeler.Widget as THeadlessWidget).Host.KeyPress(Ch);
  end;
  (Modeler.Widget as THeadlessWidget).UserKey(vkReturn, []);
end;

procedure TestTools;
var
  Watcher: TWatcher;
  Host: TWidgetHost;
  Eye, Target: TVector3;
  X1, Y1, X2, Y2: Double;
begin
  Watcher := TWatcher.Create;
  Modeler.OnChange := Watcher.Changed;
  try
    Check(Modeler.Tool = stSelect, 'selects at first');
    Modeler.Tool := stRectangle;
    Check(Watcher.Changes > 0, 'tells that the tool changed');
    Check(Modeler.ToolHint <> '', 'tells the user what to do');
    ClickAt(0, 0, 0);
    ClickAt(900, 500, 0);
    Enter('2000,1000');
    Check(Modeler.Model.NumFaces = 1, 'draws a rectangle');
    CheckNear(2e6, Modeler.Model.FaceArea(0), 1, 'as large as it was typed');
    Check(Modeler.Bounds.Max.X >= 2000, 'knows how large the model is');
    Modeler.Tool := stPushPull;
    ClickAt(900, 500, 0);
    Enter('800');
    CheckNear(1.6e9, Modeler.Model.Volume, 10, 'pulls it up');
    { A rim all around }
    Modeler.Editor.BeginStep;
    Modeler.Model.DrawPath([Vector3(1800, 0, 800), Vector3(2000, 0, 600)], False, False);
    Modeler.Editor.EndStep;
    Modeler.ZoomExtents;
    Modeler.Tool := stSelect;
    ClickAt(1000, 500, 800);
    Check(Modeler.Model.HasSelection, 'selects the top');
    Modeler.Tool := stFollow;
    ClickAt(1940, 0, 740);
    Check(Modeler.Model.NumFaces = 10, 'a slanted rim');
    SavePicture('modeler');
    Modeler.Editor.Undo;
    CheckNear(1.6e9, Modeler.Model.Volume, 10, 'undone');
    { The program navigates, and nothing is drawn then. }
    Modeler.Tool := stLine;
    Modeler.Navigation := snOrbit;
    ClickAt(1000, 500, 800);
    Check(Modeler.Editor.Measure = '', 'the tool waits');
    { Dragging beside the model turns around it, and it stays where it is. }
    Host := (Modeler.Widget as THeadlessWidget).Host;
    Modeler.Camera.Project(Modeler.Bounds.Center, X1, Y1);
    Eye := Modeler.Camera.Eye;
    Target := Modeler.Camera.Target;
    Host.MouseMove([], 5, 5);
    Host.MouseDown(mbLeft, [ssLeft], 5, 5);
    Host.MouseMove([ssLeft], 45, 65);
    Host.MouseUp(mbLeft, [], 45, 65);
    Check(Length3(Sub3(Modeler.Camera.Eye, Eye)) > 100, 'turned');
    Modeler.Camera.Project(Modeler.Bounds.Center, X2, Y2);
    CheckNear(0, Sqrt(Sqr(X2 - X1) + Sqr(Y2 - Y1)), 0.5, 'the model is at its place');
    Modeler.Camera.LookAt(Eye, Target);
    Modeler.Navigation := snNone;
  finally
    Modeler.OnChange := nil;
    Watcher.Free;
  end;
end;

{ What the tools make of clicks and numbers, as SketchUp does }
procedure TestTyping;

  procedure NewBox;
  begin
    Modeler.Clear;
    Modeler.Projection := pkPerspective;
    Modeler.Camera.LookAt(Vector3(3600, -3400, 2900), Vector3(1000, 500, 250));
    Modeler.Tool := stRectangle;
    ClickAt(0, 0, 0);
    ClickAt(900, 500, 0);
    Enter('2000,1000');
    Modeler.Tool := stPushPull;
    ClickAt(1000, 500, 0);
    ClickAt(1000, 500, 300);
    Enter('800');
    CheckNear(1.6e9, Modeler.Model.Volume, 10, 'a box');
  end;

  function HasPoint(X, Y, Z: Double): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    for I := 0 to Modeler.Model.NumPoints - 1 do
      if Length3(Sub3(Modeler.Model.Points[I], Vector3(X, Y, Z))) < 0.1 then Exit(True);
  end;

begin
  { A length after the click is for the line that was just drawn. }
  Modeler.Clear;
  Modeler.Projection := pkPerspective;
  Modeler.Camera.LookAt(Vector3(3600, -3400, 2900), Vector3(1000, 500, 250));
  Modeler.Tool := stLine;
  ClickAt(0, 0, 0);
  ClickAt(800, 0, 0);
  Enter('1500');
  Check((Modeler.Model.NumEdges = 1) and HasPoint(1500, 0, 0), 'the line gets longer');
  Enter('1400');
  Check((Modeler.Model.NumEdges = 1) and HasPoint(1400, 0, 0), 'and shorter');
  ClickAt(1400, 700, 0);
  Enter('900');
  ClickAt(0, 0, 0);
  Check(HasPoint(1400, 900, 0), 'the next line begins at the new end');
  Check(Modeler.Model.NumFaces = 1, 'and all of them close a face');
  if Modeler.Model.NumFaces = 1 then
    CheckNear(630000, Modeler.Model.FaceArea(0), 1, 'as large as the numbers say');

  NewBox;
  Modeler.Tool := stMove;
  ClickAt(2000, 0, 800);
  ClickAt(2000, 0, 1200);
  Enter('300');
  Check(HasPoint(2000, 0, 1100) and HasPoint(2000, 0, 0), 'one corner goes up');
  Check((Modeler.Model.NumEdges = 13) and (Modeler.Model.NumFaces = 7), 'and folds the top');
  Enter('200');
  Check(HasPoint(2000, 0, 1000), 'another height');
  Modeler.Editor.Undo;
  CheckNear(1.6e9, Modeler.Model.Volume, 10, 'as before');
  Modeler.Tool := stMove;
  ClickAt(1000, 0, 800);
  ClickAt(1000, -400, 800);
  Enter('300');
  Check(HasPoint(0, -300, 800) and HasPoint(2000, -300, 800), 'an edge has two');

  { The corner belongs to three faces, and the second point tells which one is meant. }
  NewBox;
  Modeler.Tool := stRectangle;
  ClickAt(2000, 0, 800);
  ClickAt(1500, 400, 800);
  Enter('500,400');
  Check(HasPoint(1500, 400, 800), 'a rectangle on the top');

  NewBox;
  Modeler.Tool := stPushPull;
  ClickAt(1000, 500, 800);
  ClickAt(1000, 500, 1000);
  Enter('-1200');
  Check(HasPoint(0, 0, -400) and (Modeler.Model.NumFaces = 6), 'typed, it goes out below');
  Modeler.Clear;
end;

{ What the tools do where they could do more than one thing: the same as SketchUp }
procedure TestHolding;

  procedure Fresh;
  begin
    Modeler.Clear;
    Modeler.Projection := pkPerspective;
    Modeler.Camera.LookAt(Vector3(3600, -3400, 2900), Vector3(1000, 500, 250));
  end;

  procedure Draw(Tool: TSketchTool; const Typed: string);
  begin
    Fresh;
    Modeler.Tool := Tool;
    ClickAt(500, 500, 0, True);
    ClickAt(900, 510, 0, True);
    Enter(Typed);
  end;

  procedure PullUp(X, Y: Double; const Typed: string);
  begin
    Modeler.Tool := stPushPull;
    ClickAt(X, Y, 0, True);
    ClickAt(X, Y, 300, True);
    Enter(Typed);
  end;

  { The largest number along an axis, only of points at this height }
  function Reach(Axis: Integer; Z: Double): Double;
  var
    I: Integer;
    P: TVector3;
    V: Double;
  begin
    Result := -1e9;
    for I := 0 to Modeler.Model.NumEdges * 2 - 1 do
    begin
      if Modeler.Model.Edges[I div 2].Dead then Continue;
      P := Modeler.Model.Points[Modeler.Model.Edges[I div 2].A];
      if Odd(I) then P := Modeler.Model.Points[Modeler.Model.Edges[I div 2].B];
      if Abs(P.Z - Z) > 1 then Continue;
      V := P.X;
      if Axis = 1 then V := P.Y;
      Result := Max(Result, V);
    end;
  end;

  procedure MoveSelection(X1, Y1, Z1, X2, Y2, Z2: Double; const Typed: string);
  begin
    Modeler.Tool := stMove;
    ClickAt(X1, Y1, Z1, True);
    ClickAt(X2, Y2, Z2, True);
    Enter(Typed);
  end;

  procedure Move(X1, Y1, Z1, X2, Y2, Z2: Double; const Typed: string);
  begin
    Modeler.Model.SelectNone;
    MoveSelection(X1, Y1, Z1, X2, Y2, Z2, Typed);
  end;

var
  X: Double;
  Door: Integer;
begin
  Sleep(500);
  { The first corner of a circle is on an axis when the mouse is close to it. }
  Draw(stCircle, '400');
  CheckNear(900, Reach(0, 0), 6, 'the radius goes along the axis');
  Move(900, 500, 0, 1100, 500, 0, '200');
  CheckNear(1100, Reach(0, 0), 6, 'a point on an axis changes the radius');
  CheckNear(1100, Reach(1, 0), 6, 'on all sides');
  Enter('100');
  CheckNear(1000, Reach(0, 0), 6, 'another number');
  Draw(stCircle, '400');
  Move(782.8, 782.8, 0, 1100, 782.8, 0, '300');
  CheckNear(1200, Reach(0, 0), 6, 'any other point moves the circle');
  CheckNear(900, Reach(1, 0), 6, 'as it is');

  Draw(stCircle, '400');
  PullUp(500, 500, '600');
  Move(500, 100, 600, 500, -100, 600, '200');
  CheckNear(1100, Reach(0, 600), 6, 'one end of a cylinder gets wider');
  CheckNear(900, Reach(0, 0), 6, 'the other one does not');
  Draw(stCircle, '400');
  PullUp(500, 500, '600');
  Move(500, 100, 300, 500, -100, 300, '200');
  CheckNear(1100, Reach(0, 600), 6, 'at its side both do');
  CheckNear(1100, Reach(0, 0), 6, 'the lower one, too');

  { Its side cannot be pushed, and a number is still for the push before. }
  Draw(stCircle, '400');
  PullUp(500, 500, '600');
  ClickAt(560, 120, 300, True);
  Check(Pos('둥근', Modeler.ToolHint) > 0, 'a round face cannot be pushed');
  Enter('700');
  CheckNear(900, Reach(0, 700), 6, 'the cylinder gets higher instead');

  Draw(stPolygon, '400');
  Move(900, 500, 0, 1100, 500, 0, '200');
  CheckNear(1100, Reach(0, 0), 6, 'a polygon has a radius, too');
  Draw(stPolygon, '400');
  Move(800, 326.8, 0, 1000, 326.8, 0, '200');
  CheckNear(1100, Reach(0, 0), 6, 'in the middle of an edge');
  CheckNear(846.4, Reach(1, 0), 6, 'all of it moves');

  { The same at the corner of a prism, also when the mouse is nearer to the edge below it }
  Draw(stPolygon, '400');
  PullUp(500, 500, '500');
  Move(900, 500, 490, 1100, 500, 490, '200');
  CheckNear(1100, Reach(0, 500), 6, 'the end of a prism gets wider');
  CheckNear(1019.6, Reach(1, 500), 6, 'all of it');
  CheckNear(900, Reach(0, 0), 6, 'the other one does not');

  { At any other corner the end of the prism only goes up and down, at a side edge both ends
    get wider or all of it goes, and a wall takes all of it along where it looks. }
  Draw(stPolygon, '400');
  PullUp(500, 500, '500');
  Move(700, 153.6, 500, 700, 153.6, 900, '200');
  CheckNear(900, Reach(0, 700), 6, 'the end goes up as a whole');
  CheckNear(900, Reach(0, 0), 6, 'over the other one');
  Draw(stPolygon, '400');
  PullUp(500, 500, '500');
  Move(700, 153.6, 500, 900, 153.6, 500, '200');
  CheckNear(900, Reach(0, 300), 6, 'or down, but not to the side');
  Draw(stPolygon, '400');
  PullUp(500, 500, '500');
  Move(900, 500, 250, 1100, 500, 250, '200');
  CheckNear(1100, Reach(0, 500), 6, 'an edge at the side makes the prism wider');
  CheckNear(1100, Reach(0, 0), 6, 'at both ends');
  Draw(stPolygon, '400');
  PullUp(500, 500, '500');
  Move(700, 153.6, 250, 850, 0, 250, '200');
  CheckNear(1039.7, Reach(0, 500), 6, 'another edge takes all of it along');
  CheckNear(1039.7, Reach(0, 0), 6, 'level');
  Draw(stPolygon, '400');
  PullUp(500, 500, '500');
  Move(800, 326.8, 250, 1000, 200, 250, '200');
  CheckNear(1073.2, Reach(0, 500), 6, 'a wall takes it along where it looks');
  CheckNear(746.4, Reach(1, 0), 6, 'at both ends');

  { What a step picked by itself is not selected after it is undone, either. }
  Draw(stCircle, '400');
  Move(782.8, 782.8, 0, 1100, 782.8, 0, '300');
  Modeler.Editor.Undo;
  CheckNear(900, Reach(0, 0), 6, 'the circle is back');
  Check(not Modeler.Model.HasSelection, 'and is not selected');
  Modeler.Editor.Redo;
  Modeler.Editor.Undo;
  Check(not Modeler.Model.HasSelection, 'nor after doing it again');
  Modeler.Model.SelectEdge(0, True);
  MoveSelection(782.8, 782.8, 0, 1100, 782.8, 0, '300');
  Modeler.Editor.Undo;
  Check(Modeler.Model.Edges[0].Selected, 'what the user selected stays');

  { Arcs }
  Fresh;
  Modeler.Tool := stArc;
  ClickAt(0, 0, 0, True);
  ClickAt(1000, 0, 0, True);
  ClickAt(500, 300, 0, True);
  Move(1000, 0, 0, 1300, 0, 0, '200');
  CheckNear(1200, Reach(0, 0), 6, 'the end of an arc');
  CheckNear(360, Reach(1, 0), 6, 'and it keeps its form');
  Move(600, 360, 0, 600, 600, 0, '200');
  CheckNear(560, Reach(1, 0), 6, 'its middle makes it higher');
  CheckNear(1200, Reach(0, 0), 6, 'between the same ends');

  { A corner stays where no face has to fold, unless the user holds an axis. }
  Fresh;
  Modeler.Tool := stRectangle;
  ClickAt(0, 0, 0, True);
  ClickAt(900, 500, 0, True);
  Enter('2000,1000');
  Move(2000, 0, 0, 2000, 0, 400, '300');
  Check((Modeler.Model.NumFaces = 1) and (Reach(0, 300) < 0), 'it stays flat');
  Modeler.Editor.Undo;
  Modeler.Tool := stMove;
  ClickAt(2000, 0, 0, True);
  (Modeler.Widget as THeadlessWidget).UserKey(vkUp, []);
  ClickAt(2000, 0, 400, True);
  Enter('300');
  CheckNear(2000, Reach(0, 300), 6, 'along the axis it goes up');
  Check(Modeler.Model.NumFaces = 2, 'and folds');

  { From a corner without a selection all edges there turn, also at the origin. }
  Fresh;
  Modeler.Tool := stRectangle;
  ClickAt(0, 0, 0, True);
  ClickAt(900, 500, 0, True);
  Enter('1000,1000');
  Modeler.Tool := stRotate;
  ClickAt(0, 0, 0, True);
  ClickAt(800, 0, 0, True);
  ClickAt(700, 300, 0, True);
  Enter('45');
  CheckNear(1000, Reach(1, 0), 6, 'the far corner stays');
  if Modeler.Model.NumFaces = 1 then
    CheckNear(707107, Modeler.Model.FaceArea(0), 10, 'both edges have turned');
  Check(not Modeler.Model.HasSelection, 'and nothing is selected');

  { A push does not stick to an edge that goes the same way. }
  Fresh;
  Modeler.Tool := stRectangle;
  ClickAt(0, 0, 0, True);
  ClickAt(900, 500, 0, True);
  Enter('2000,1000');
  PullUp(1000, 500, '800');
  Modeler.Tool := stRectangle;
  ClickAt(2000, 0, 0, True);
  ClickAt(2500, 400, 0, True);
  Enter('600,400');
  PullUp(2300, 200, '500');
  ClickAt(2300, 200, 500, True);
  ClickAt(2300, 200, 700, True);
  Enter('100');
  CheckNear(2600, Reach(0, 600), 6, 'up, as the mouse went');

  { Next to a side that leans over, a face does not go in. }
  Fresh;
  Modeler.Tool := stRectangle;
  ClickAt(0, 0, 0, True);
  ClickAt(900, 500, 0, True);
  Enter('2000,1000');
  PullUp(1000, 500, '800');
  Move(1000, 0, 800, 1000, -400, 800, '300');
  X := Modeler.Model.Volume;
  Modeler.Tool := stPushPull;
  ClickAt(1000, -150, 400, True);
  ClickAt(1000, 150, 300, True);
  Enter('-200');
  Check(Modeler.Model.Volume >= X - 1, 'it is not cut');

  { A group that goes does not stick to itself, nor hide what is behind the place that it
    leaves. A copy can stick to it. }
  Fresh;
  Modeler.Model.BeginChange;
  Modeler.Model.DrawPath([Vector3(-3000, 2000, -4000), Vector3(4000, 2000, -4000),
    Vector3(4000, 2000, 4000), Vector3(-3000, 2000, 4000)], True, False);
  Modeler.Model.SelectAll;
  Modeler.Model.MakePart(True, 'Wall');
  Modeler.Model.SelectNone;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 0, 1000),
    Vector3(400, 0, 800)], True, False);
  Modeler.Model.SelectAll;
  Modeler.Model.SelectPlace(0, False);
  Modeler.Model.MakePart(True, 'Door');
  Modeler.Model.EndChange;
  Door := 0;
  CheckNear(0, Modeler.Model.Places[1].Place.Origin.X, 0.01, 'two groups in one step');
  if Abs(Modeler.Model.Places[0].Place.Origin.Y) > 1 then Door := 1;
  Modeler.Tool := stMove;
  ClickAt(1000, 0, 0, True);
  ClickAt(400, 0, 800, True);
  CheckNear(2000, Modeler.Model.Places[Door].Place.Origin.Y, 1, 'onto the wall behind it');
  Modeler.Editor.Undo;
  Modeler.Model.SelectNone;
  Modeler.Model.SelectPlace(Door, True);
  Modeler.Tool := stMove;
  (Modeler.Widget as THeadlessWidget).UserKey(vkMenu, []);
  ClickAt(1000, 0, 0, True);
  ClickAt(400, 0, 800, True);
  Check(Modeler.Model.NumPlaces = 3, 'a copy');
  if Modeler.Model.NumPlaces = 3 then
    CheckNear(800, Modeler.Model.Places[2].Place.Origin.Z, 1, 'at the corner of the first one');
  Modeler.Clear;
  Modeler.Projection := pkParallel;
  Modeler.Camera.Ratio := 1.5;
  Modeler.HomeView;
  Check((Modeler.Projection = pkPerspective) and (Modeler.Camera.Ratio = 0) and
    (Length3(Sub3(Modeler.Camera.Eye, Vector3(3600, -7000, 2600))) < 0.01),
    'the camera is where it was in the beginning');
end;

procedure TestSizeLooks;
var
  Editor: TSketchEditor;
  Size: TSketchSize;
begin
  Editor := Modeler.Editor;
  Size := Default(TSketchSize);
  Size.A := Vector3(0, 0, 0);
  Size.B := Vector3(1000, 0, 0);
  Size.Way := Vector3(0, -400, 0);
  Editor.BeginStep;
  Modeler.Model.SelectNone;
  Modeler.Model.SelectSize(Modeler.Model.AddSize(Size), True);
  Modeler.Model.SelectSize(Modeler.Model.AddSize(NewLabel(Vector3(0, 0, 0),
    Vector3(300, 0, 300), 'Here')), True);
  Editor.EndStep;
  Editor.LaySizes(True);
  Check(Modeler.Model.Sizes[0].Along and not Modeler.Model.Sizes[1].Along,
    'only the text of a dimension lies');
  Check(Editor.SizeAlong, 'also those of the next ones');
  Editor.EndSizes(seSlash);
  Check((Modeler.Model.Sizes[0].Ends = seSlash) and (Modeler.Model.Sizes[1].Ends = seSlash),
    'both have other ends');
  SavePicture('lying-text');
  Editor.EndSizes(seSlash);
  Editor.Undo;
  Check((Modeler.Model.Sizes[0].Ends = seArrow) and Modeler.Model.Sizes[0].Along,
    'the same again was no step');
  Modeler.Model.SelectNone;
  Editor.LaySizes(False);
  Check(Editor.SizeAlong, 'nothing is selected');
  Modeler.Model.SelectSize(0, True);
  Editor.LaySizes(False);
  Editor.EndSizes(seArrow);
  Check(not Editor.SizeAlong and (Editor.SizeEnds = seArrow), 'as before');
  while Modeler.Model.NumSizes > 0 do
    Editor.Undo;
end;

procedure TestLabels;
var
  Watcher: TWatcher;
  Feet: TSketchUnits;
  Red: TSketchMaterial;
  Host: TWidgetHost;
  X, Y: Double;
begin
  Watcher := TWatcher.Create;
  Modeler.OnWrite := Watcher.Write;
  try
    Modeler.Tool := stLabel;
    ClickAt(1000, 500, 800);
    ClickAt(1000, 500, 1100);
    Check((Watcher.Changes = 1) and (Modeler.Model.NumSizes = 0), 'nothing was written');
    Watcher.Text := 'top'#10'of it';
    ClickAt(1000, 500, 800);
    ClickAt(1000, 500, 1100);
    Check(Modeler.Model.NumSizes = 1, 'writes a label');
    if Modeler.Model.NumSizes = 1 then
    begin
      Check(Modeler.Model.Sizes[0].Kind = zkLabel, 'that is a label');
      Check(Modeler.Model.Sizes[0].Text = 'top'#10'of it', 'with this text');
      CheckNear(800, Modeler.Model.Sizes[0].A.Z, 20, 'at the point');
    end;
    SavePicture('label');
    Modeler.Editor.Undo;
    Check(Modeler.Model.NumSizes = 0, 'undone');
    { Where nothing is, the text stays in the picture. }
    Watcher.Text := 'Plan';
    Modeler.Tool := stLabel;
    Host := (Modeler.Widget as THeadlessWidget).Host;
    Host.MouseMove([], 80, 60);
    Host.MouseDown(mbLeft, [ssLeft], 80, 60);
    Host.MouseUp(mbLeft, [], 80, 60);
    Sleep(500);
    Check((Modeler.Model.NumSizes = 1) and Modeler.Model.Sizes[0].Fixed, 'a fixed text');
    if Modeler.Model.NumSizes = 1 then
    begin
      CheckNear(0.1, Modeler.Model.Sizes[0].FixedX, 0.01, 'where the click was, X');
      CheckNear(0.1, Modeler.Model.Sizes[0].FixedY, 0.01, 'where the click was, Y');
      { A click on it paints it. }
      Red := Default(TSketchMaterial);
      Red.Name := 'Red';
      Red.Color := $0000FF;
      Red.Opacity := 1;
      Modeler.Editor.Brush := Red;
      Modeler.Tool := stPaint;
      Host.MouseMove([], 86, 56);
      Host.MouseDown(mbLeft, [ssLeft], 86, 56);
      Host.MouseUp(mbLeft, [], 86, 56);
      Sleep(500);
      Check(Modeler.Model.Sizes[0].Paint = 1, 'painted');
      Modeler.Editor.Undo;
      Check(Modeler.Model.Sizes[0].Paint = 0, 'and not');
      SavePicture('fixed');
      Modeler.Editor.Undo;
    end;
    Check(Modeler.Model.NumSizes = 0, 'the fixed text is undone');
    { Lengths are typed and told in the units of the model. }
    Feet := Millimeters;
    Feet.Format := ufArchitectural;
    Feet.Precision := 4;
    Modeler.Model.Units := Feet;
    Modeler.Tool := stLine;
    ClickAt(0, 0, 800);
    Modeler.Camera.Project(Vector3(0, 0, 1100), X, Y);
    (Modeler.Widget as THeadlessWidget).Host.MouseMove([], Round(X), Round(Y));
    Enter('2'' 6"');
    CheckNear(762, Modeler.Model.EdgeLength(Modeler.Model.NumEdges - 1), 0.01, 'feet');
    Modeler.Editor.Undo;
    Modeler.Model.Units := Millimeters;
  finally
    Modeler.Tool := stSelect;
    Modeler.OnWrite := nil;
    Watcher.Free;
  end;
end;

{ The side of a cylinder has 24 faces, but looks like one and is used as one. }
procedure TestSurfaces;
var
  Side: TVector3;
  Red: TSketchMaterial;

  function Count(Painted: Boolean): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to Modeler.Model.NumFaces - 1 do
      if Painted and (Modeler.Model.Faces[I].Paint.Front > 0) or
        not Painted and Modeler.Model.Faces[I].Selected then
        Inc(Result);
  end;

  function CountEdges: Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to Modeler.Model.NumEdges - 1 do
      if Modeler.Model.Edges[I].Selected then Inc(Result);
  end;

  procedure Drag(X1, Y1, X2, Y2: Integer);
  var
    Host: TWidgetHost;
  begin
    Host := (Modeler.Widget as THeadlessWidget).Host;
    Host.MouseMove([], X1, Y1);
    Host.MouseDown(mbLeft, [ssLeft], X1, Y1);
    Host.MouseMove([ssLeft], (X1 + X2) div 2, (Y1 + Y2) div 2);
    Host.MouseMove([ssLeft], X2, Y2);
    Host.MouseUp(mbLeft, [], X2, Y2);
    Sleep(500);
  end;

  procedure DoubleClick(const P: TVector3);
  var
    X, Y: Double;
    Host: TWidgetHost;
    I: Integer;
  begin
    Modeler.Camera.Project(P, X, Y);
    Host := (Modeler.Widget as THeadlessWidget).Host;
    for I := 1 to 2 do
    begin
      Host.MouseDown(mbLeft, [ssLeft], Round(X), Round(Y));
      Host.MouseUp(mbLeft, [], Round(X), Round(Y));
    end;
    Sleep(500);
  end;

  procedure SideInFrame(out X1, X2, Y: Integer);
  var
    A, B, C, D: Double;
  begin
    Modeler.Camera.Project(Vector3(-1000, 0, 400), A, B);
    Modeler.Camera.Project(Vector3(1000, 0, 400), C, D);
    X1 := Round(Min(A, C));
    X2 := Round(Max(A, C));
    Y := Round((B + D) / 2);
  end;

var
  X1, X2, Y: Integer;
begin
  Modeler.Clear;
  Modeler.Tool := stCircle;
  ClickAt(0, 0, 0);
  ClickAt(500, 0, 0);
  Enter('1000');
  Modeler.Tool := stPushPull;
  ClickAt(100, 100, 0);
  Enter('800');
  Check(Modeler.Model.NumFaces = 26, 'a cylinder');
  Modeler.ZoomExtents;
  { In the middle of a face on the near side }
  Side := Vector3(1000 * Cos(Pi / 24) * Cos(-11 * Pi / 24),
    1000 * Cos(Pi / 24) * Sin(-11 * Pi / 24), 400);
  Modeler.Tool := stSelect;
  ClickAt(Side.X, Side.Y, Side.Z);
  Check(Count(False) = 24, 'selects the whole side');
  Check(CountEdges = 0, 'without edges');
  ClickAt(0, 0, 800);
  Check(Count(False) = 1, 'the top is flat and alone');
  DoubleClick(Side);
  Check(Count(False) = 24, 'the side again');
  Check(CountEdges = 48, 'with both rims and nothing between');
  Modeler.Model.SelectNone;
  SideInFrame(X1, X2, Y);
  Drag(X2 - 40, Y + 4, X2 - 60, Y - 4);
  Check(Count(False) in [0, 24], 'a box takes all of it or nothing');
  Drag(10, 10, Modeler.Width - 10, Modeler.Height - 10);
  Check(Count(False) = 26, 'a box around all');
  { Only a part of the side is in this one. }
  Drag((X1 + X2) div 2, 10, Modeler.Width - 10, Modeler.Height - 10);
  Check(Count(False) = 0, 'a box around half of it');
  Modeler.Model.SelectNone;
  Red := Default(TSketchMaterial);
  Red.Name := 'Red';
  Red.Color := $2020C0;
  Red.Opacity := 1;
  Modeler.Editor.Brush := Red;
  Modeler.Tool := stPaint;
  ClickAt(Side.X, Side.Y, Side.Z);
  Check(Count(True) = 24, 'paints the whole side');
  SavePicture('surface');
  Modeler.Editor.Undo;
  Check(Count(True) = 0, 'and back in one step');
end;

{ A picture on the top of a box, moved with its pins }
procedure TestTexture;
var
  Editor: TSketchEditor;
  Material: TSketchMaterial;
  Bitmap: TBitmap;
  Png: TPngImage;
  Stream: TBytesStream;
  I, Top, Front, Before: Integer;
  Plain: TTextureMap;

  function FaceTo(X, Y, Z: Double): Integer;
  var
    I: Integer;
  begin
    Result := -1;
    for I := 0 to Modeler.Model.NumFaces - 1 do
      if Dot3(Modeler.Model.Faces[I].Normal, Vector3(X, Y, Z)) > 0.9 then Result := I;
  end;

  { Where the lower left corner of the picture and the one above are on the top }
  procedure CheckPins(X1, Y1, X2, Y2: Double; const What: string);
  var
    Map: TTextureMap;
    Pins: TTexturePins;
    P, Q: TVector3;
  begin
    Check(Modeler.Model.TextureOf(FaceTo(0, 0, 1), False, Map), What + ': a picture');
    P := Vector3(X1, Y1, 500);
    Q := Vector3(X2, Y2, 500);
    Check(PinsOf(Map, Vector3(0, 0, 1), P, Pins), What);
    CheckNear(Round(Map[0] * P.X + Map[1] * P.Y + Map[2] * P.Z + Map[3]),
      Map[0] * P.X + Map[1] * P.Y + Map[2] * P.Z + Map[3], 0.02, What + ': across');
    CheckNear(1, Map[4] * (Q.X - P.X) + Map[5] * (Q.Y - P.Y), 0.04, What + ': up');
    CheckNear(0, Map[0] * (Q.X - P.X) + Map[1] * (Q.Y - P.Y), 0.02, What + ': straight');
  end;

  procedure Drag(const A, B: TVector3; Shift: TShiftState = []);
  var
    X, Y: Double;
    Host: TWidgetHost;
  begin
    Host := (Modeler.Widget as THeadlessWidget).Host;
    Modeler.Camera.Project(A, X, Y);
    Host.MouseMove([], Round(X), Round(Y));
    Host.MouseDown(mbLeft, [ssLeft], Round(X), Round(Y));
    Modeler.Camera.Project(B, X, Y);
    Host.MouseMove([ssLeft] + Shift, Round(X), Round(Y));
    Host.MouseUp(mbLeft, Shift, Round(X), Round(Y));
  end;

  { What is seen around a point, or nil without a graphics card }
  function Middle(const P: TVector3): TBitmap;
  var
    X, Y: Double;
    All: TBitmap;
  begin
    if not CanDraw then Exit(nil);
    Check(Modeler.Camera.Project(P, X, Y), 'seen');
    All := TBitmap.Create;
    Modeler.CopyTo(All);
    Result := TBitmap.Create;
    Result.SetSize(60, 20);
    Result.Canvas.Draw(30 - Round(X * All.Width / Modeler.Width),
      10 - Round(Y * All.Height / Modeler.Height), All);
    All.Free;
  end;

  procedure CompareMiddle(Old: TBitmap; const P: TVector3; const What: string);
  var
    New: TBitmap;
    X, Y, Other, Kinds: Integer;
    First: TColor;
  begin
    if Old = nil then Exit;
    New := Middle(P);
    Other := 0;
    Kinds := 0;
    First := Old.Canvas.Pixels[0, 0];
    for X := 0 to 59 do
      for Y := 0 to 19 do
      begin
        if Old.Canvas.Pixels[X, Y] <> First then Inc(Kinds);
        if Abs((ColorToRGB(Old.Canvas.Pixels[X, Y]) and $FF) -
          (ColorToRGB(New.Canvas.Pixels[X, Y]) and $FF)) > 24 then Inc(Other);
      end;
    New.Free;
    Check(Kinds > 50, What + ': there is something to see');
    Check(Other < 12, Format('%s: %d pixels are different', [What, Other]));
  end;

begin
  Modeler.Clear;
  Editor := Modeler.Editor;
  Editor.BeginStep;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(3000, 0, 0), Vector3(3000, 2000, 0),
    Vector3(0, 2000, 0)], True, False);
  Editor.EndStep;
  Editor.BeginStep;
  Modeler.Model.PushPull(0, 500 * Modeler.Model.Faces[0].Normal.Z);
  Editor.EndStep;
  Modeler.ZoomExtents;

  { A picture whose corners look different }
  Bitmap := TBitmap.Create;
  Png := TPngImage.Create;
  Stream := TBytesStream.Create;
  Bitmap.SetSize(64, 64);
  Bitmap.Canvas.Brush.Color := $00E8F0F0;
  Bitmap.Canvas.FillRect(Rect(0, 0, 64, 64));
  Bitmap.Canvas.Brush.Color := $002020C0;
  Bitmap.Canvas.FillRect(Rect(4, 36, 28, 60));
  Bitmap.Canvas.Brush.Color := $00C02020;
  Bitmap.Canvas.FillRect(Rect(4, 4, 28, 16));
  Bitmap.Canvas.Brush.Color := $0020A020;
  Bitmap.Canvas.FillRect(Rect(44, 44, 60, 60));
  Png.Assign(Bitmap);
  Png.SaveToStream(Stream);
  Material := Default(TSketchMaterial);
  Material.Name := 'Tiles';
  Material.Color := $FFFFFF;
  Material.Opacity := 1;
  Material.Width := 1000;
  Material.Height := 1000;
  Material.Image := Copy(Stream.Bytes, 0, Stream.Size);
  Stream.Free;
  Png.Free;
  Bitmap.Free;

  Modeler.Tool := stTexture;
  Check(Modeler.ToolHint <> '', 'tells what to click');
  ClickAt(1500, 1000, 500);
  Check(Pos('무늬가 없습니다', Modeler.ToolHint) > 0, 'a face without a picture');
  Check(not Editor.ChangeTexture(tcTurn), 'nothing to turn');
  Check(not Modeler.Model.Changing, 'and nothing is left open');
  Editor.Brush := Material;
  Modeler.Tool := stPaint;
  ClickAt(1500, 1000, 500);
  Top := FaceTo(0, 0, 1);
  Check(Modeler.Model.Faces[Top].Paint.Front = 1, 'painted');
  Check(Modeler.Model.TextureOf(Top, False, Plain), 'with a picture');

  Modeler.Tool := stTexture;
  ClickAt(1500, 1000 + 450, 500);
  Check(not Modeler.Model.Changing, 'a click only takes the face');
  Check(Modeler.Measure = '1000.0 mm, 1000.0 mm', 'how large it is: ' + Modeler.Measure);
  SavePicture('texture-pins');
  Before := Modeler.Model.Faces[Top].Paint.Front;
  Drag(Vector3(1300, 1400, 500), Vector3(1550, 1600, 500));
  Check(not Modeler.Model.Changing, 'dragged');
  CheckPins(1250, 1200, 1250, 2200, 'moved with the mouse');
  Editor.Undo;
  Check(Modeler.Model.Faces[Top].Paint.FrontMap = nil, 'one step');
  Editor.Redo;
  CheckPins(1250, 1200, 1250, 2200, 'and again');
  Editor.Undo;

  { The first pin goes to a corner of the face. }
  Drag(Vector3(1000, 1000, 500), Vector3(12, 14, 500));
  CheckPins(0, 0, 0, 1000, 'the red pin');
  Check(Abs(Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap[3]) < 1.0001, 'exactly');
  Editor.Undo;
  { A quarter turn around the first pin, and only half as large }
  Drag(Vector3(2000, 1000, 500), Vector3(1000, 1500, 500));
  CheckPins(1000, 1000, 500, 1000, 'the green pin');
  SavePicture('texture-turned');
  Editor.Undo;
  Drag(Vector3(2000, 1000, 500), Vector3(1000, 1500, 500), [ssShift]);
  CheckPins(1000, 1000, 0, 1000, 'which only turns with Shift');
  Editor.Undo;
  Drag(Vector3(1000, 2000, 500), Vector3(1000, 1500, 500));
  CheckPins(1000, 1000, 1000, 1500, 'the blue pin');
  Editor.Undo;
  Drag(Vector3(2000, 2000, 500), Vector3(1700, 1500, 500));
  Plain := Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap;
  Check((Abs(Plain[8]) > 1e-9) and (Abs(Plain[9]) > 1e-9), 'the yellow pin');
  SavePicture('texture-distorted');
  Check(Editor.ChangeTexture(tcReset), 'reset');
  Check(Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap = nil, 'as painted');
  Editor.Undo;
  Editor.Undo;
  Check(Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap = nil, 'and back');

  { Two clicks, and Esc in between }
  ClickAt(1300, 1400, 500);
  Check(Modeler.Model.Changing, 'it follows the mouse');
  (Modeler.Widget as THeadlessWidget).UserKey(vkEscape, []);
  Check(not Modeler.Model.Changing and
    (Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap = nil), 'Esc');
  Check(Modeler.Measure <> '', 'the face is still taken');
  ClickAt(1300, 1400, 500);
  ClickAt(1300, 1400, 500);
  Check(not Modeler.Model.Changing, 'twice at the same place');
  Editor.Undo;
  Check(Modeler.Model.NumMaterials = 0, 'is no step');
  Editor.Redo;

  { Typed numbers }
  ClickAt(1500, 1450, 500);
  Enter('90');
  CheckPins(1000, 1000, 0, 1000, 'typed angle');
  Enter('-90');
  Enter('600,300');
  CheckPins(1000, 1000, 1000, 1300, 'typed size');
  Check(Modeler.Measure = '600.0 mm, 300.0 mm', 'tells it');
  Enter('2x');
  Check(Modeler.Measure = '1200.0 mm, 600.0 mm', 'twice');
  Enter('/4');
  Check(Modeler.Measure = '300.0 mm, 150.0 mm', 'a quarter');
  Enter('0,5');
  Check(Pos('0보다', Modeler.ToolHint) > 0, 'no picture without a width');
  Check(Editor.ChangeTexture(tcReset), 'plain again');
  Check(Editor.ChangeTexture(tcTurn), 'turns');
  CheckPins(2000, 1000, 1000, 1000, 'around the middle');
  Check(Editor.ChangeTexture(tcTurn, -90) and Editor.ChangeTexture(tcFlipAcross), 'flips');
  CheckPins(2000, 1000, 2000, 2000, 'across');
  Check(Editor.ChangeTexture(tcFlipAcross) and Editor.ChangeTexture(tcFlipUp), 'flips');
  CheckPins(1000, 2000, 1000, 1000, 'up');
  Editor.ChangeTexture(tcReset);
  (Modeler.Widget as THeadlessWidget).UserKey(vkReturn, []);
  Check(Modeler.Measure = '', 'Enter ends it');

  { A face that is selected needs no click, and several change at once. }
  Front := FaceTo(0, -1, 0);
  Editor.BeginStep;
  Modeler.Model.PaintFace(Front, Before, False);
  Modeler.Model.SelectNone;
  Editor.EndStep;
  Modeler.Model.SelectSurface(Front, True);
  Modeler.Tool := stTexture;
  Check(Modeler.Measure <> '', 'the selected face');
  Modeler.Tool := stSelect;
  Modeler.Model.SelectSurface(FaceTo(0, 0, 1), True);
  Check(Editor.ChangeTexture(tcTurn), 'two at once');
  Check((Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap <> nil) and
    (Modeler.Model.Faces[FaceTo(0, -1, 0)].Paint.FrontMap <> nil), 'both turned');
  SavePicture('texture-both');
  Editor.Undo;
  Check(Modeler.Model.Faces[FaceTo(0, 0, 1)].Paint.FrontMap = nil, 'in one step');

  { Inside of a group that stands somewhere else }
  Editor.BeginStep;
  Modeler.Model.SelectAll;
  Modeler.Model.MakePart(True, 'Box');
  Modeler.Model.MoveSelected(Vector3(700, 0, 0));
  Modeler.Model.SelectNone;
  Editor.EndStep;
  Modeler.Tool := stTexture;
  ClickAt(2200, 1450, 500);
  Check(Pos('두 번 눌러', Modeler.ToolHint) > 0, 'a closed group: ' + Modeler.ToolHint);
  Modeler.Model.OpenPart(0);
  ClickAt(2200, 1450, 500);
  Drag(Vector3(2100, 1400, 500), Vector3(2350, 1600, 500));
  CheckPins(1950, 1200, 1950, 2200, 'in a group');
  Editor.ClosePart;
  Check(Modeler.Measure = '', 'gone when the group is closed');
  Top := -1;
  for I := 0 to High(Modeler.Model.Parts[0].Content.Faces) do
    if Modeler.Model.Parts[0].Content.Faces[I].Normal.Z > 0.9 then Top := I;
  CheckNear(-0.25, Modeler.Model.Parts[0].Content.Faces[Top].Paint.FrontMap[3], 0.02,
    'kept with the group');

  { The pictures of a group stay where they are when it is opened, also those that the faces
    only have from the group. }
  Modeler.Tool := stSelect;
  Modeler.Model.OpenPart(0);
  Editor.BeginStep;
  for I := 0 to Modeler.Model.NumFaces - 1 do
    Modeler.Model.PaintFace(I, 0, False);
  Editor.EndStep;
  Modeler.Model.ClosePart;
  Editor.BeginStep;
  for I := 0 to Modeler.Model.NumPlaces - 1 do
    Modeler.Model.PaintPlace(I, 1);
  Modeler.Model.SelectAll;
  Modeler.Model.RotateSelected(Vector3(0, 0, 0), Vector3(0, 0, 1), 0.3);
  Modeler.Model.ScaleSelected(Vector3(0, 0, 0), Vector3(-1.2, 0.9, 1.5));
  Modeler.Model.SelectNone;
  Editor.EndStep;
  Modeler.ZoomExtents;
  Bitmap := Middle(Vector3(-1500, 700, 0));
  Modeler.Model.OpenPart(0);
  CompareMiddle(Bitmap, Vector3(-1500, 700, 0), 'the picture of an open group');
  SavePicture('texture-open');
  Bitmap.Free;
  Modeler.Clear;
end;

{ Two boxes that overlap at a corner, and one without a side }
procedure TestSolids;
var
  Editor: TSketchEditor;

  procedure Add(X, Y, Z, Size: Double; IsOpen: Boolean = False);
  begin
    Editor.BeginStep;
    Modeler.Model.DrawPath([Vector3(X, Y, Z), Vector3(X + Size, Y, Z),
      Vector3(X + Size, Y + Size, Z), Vector3(X, Y + Size, Z)], True, False);
    Editor.EndStep;
    Editor.BeginStep;
    Modeler.Model.PushPull(0, Size * Modeler.Model.Faces[0].Normal.Z);
    if IsOpen then Modeler.Model.EraseFace(0);
    Editor.EndStep;
    Modeler.Model.SelectAll;
    while Editor.HasPlaceSelected do
    begin
      Modeler.Model.SelectNone;
      Modeler.Model.SelectFace(0, True);
      Modeler.Model.SelectConnected;
    end;
    Editor.MakePart(True, 'Box');
    Modeler.Model.SelectNone;
  end;

  procedure Prepare;
  begin
    Modeler.Clear;
    Add(0, 0, 0, 1000);
    Add(500, -500, 500, 1000);
    Add(2500, 0, 0, 600, True);
    Modeler.ZoomExtents;
  end;

  procedure ClickFirst;
  begin
    ClickAt(200, 0, 200);
  end;

  procedure ClickSecond;
  begin
    ClickAt(900, -500, 900);
  end;

  function Space(Index: Integer): Double;
  begin
    Result := SolidVolume(Modeler.Model.PlacedContent(Index));
  end;

begin
  Editor := Modeler.Editor;
  Prepare;
  Check(Modeler.Model.NumPlaces = 3, 'three boxes');
  Modeler.Tool := stUnion;
  Check(Pos('첫 번째', Modeler.ToolHint) > 0, Modeler.ToolHint);
  ClickFirst;
  Check(Modeler.Model.Places[0].Selected and (Modeler.Model.NumPlaces = 3), 'the first one');
  Check(Pos('다음', Modeler.ToolHint) > 0, Modeler.ToolHint);
  ClickAt(2700, 0, 300);
  Check((Modeler.Model.NumPlaces = 3) and Modeler.Model.Places[0].Selected, 'an open one');
  Check(Pos('아닙니다', Modeler.ToolHint) > 0, Modeler.ToolHint);
  ClickSecond;
  Check(Modeler.Model.NumPlaces = 2, 'joined');
  Check(Modeler.Model.Places[1].Selected, 'and ready for the next one');
  CheckNear(1.875e9, Space(1), 10, 'both');
  SavePicture('union');
  Editor.Undo;
  Check(Modeler.Model.NumPlaces = 3, 'undone in one step');

  Prepare;
  Modeler.Tool := stSubtract;
  ClickSecond;
  ClickFirst;
  Check((Modeler.Model.NumPlaces = 2) and not Modeler.Model.HasSelection, 'taken out');
  CheckNear(8.75e8, Space(1), 10, 'taken out');
  SavePicture('subtract');

  Prepare;
  Modeler.Tool := stTrim;
  ClickSecond;
  ClickFirst;
  Check(Modeler.Model.NumPlaces = 3, 'the one that cuts stays');
  Check(Editor.HasPlaceSelected, 'and cuts the next one');
  (Modeler.Widget as THeadlessWidget).UserKey(vkEscape, []);
  Check(not Modeler.Model.HasSelection, 'Esc begins again');

  Prepare;
  Modeler.Tool := stSplit;
  ClickFirst;
  ClickSecond;
  Check(Modeler.Model.NumPlaces = 4, 'three parts and the open box');

  { What is selected is used at once. }
  Prepare;
  Modeler.Model.SelectPlace(0, True);
  Modeler.Model.SelectPlace(1, True);
  Modeler.Tool := stIntersect;
  Check(Modeler.Model.NumPlaces = 2, 'at once');
  CheckNear(1.25e8, Space(1), 10, 'the common part');
  Editor.Undo;
  Modeler.Model.SelectNone;
  Modeler.Model.SelectPlace(0, True);
  Modeler.Model.SelectPlace(2, True);
  Modeler.Tool := stShell;
  Check(Modeler.Model.NumPlaces = 3, 'not with an open one');

  { Apart }
  Modeler.Clear;
  Add(0, 0, 0, 500);
  Add(1000, 0, 0, 500);
  Modeler.ZoomExtents;
  Modeler.Tool := stSubtract;
  ClickAt(200, 0, 200);
  ClickAt(1200, 0, 200);
  Check(Modeler.Model.NumPlaces = 2, 'nothing happens');
  Check(Pos('겹치지', Modeler.ToolHint) > 0, Modeler.ToolHint);
  Modeler.Tool := stSelect;
end;

{ The tool, the frame of a section plane in the picture, and the file }
procedure TestSections;
var
  Editor: TSketchEditor;
  Host: THeadlessWidget;
  FileName: string;
  Style: TSketchStyle;
  Corner: TVector3;
  Frame: TSectionFrame;
  Section: TSketchSection;
  X1, Y1, X2, Y2: Double;

  procedure DoubleClick(const P: TVector3);
  var
    X, Y: Double;
    I: Integer;
  begin
    Modeler.Camera.Project(P, X, Y);
    for I := 1 to 2 do
    begin
      Host.Host.MouseDown(mbLeft, [ssLeft], Round(X), Round(Y));
      Host.Host.MouseUp(mbLeft, [], Round(X), Round(Y));
    end;
    Sleep(500);
  end;

  procedure ClickOn(const P: TVector3);
  begin
    ClickAt(P.X, P.Y, P.Z);
  end;

  { The sheet of the plane lies behind what fills the cut, and never shines through. }
  procedure CheckFill;
  var
    Bitmaps: array[0..1] of TBitmap;
    I, J, Wrong: Integer;
    X, Y: Double;
    Look: TSketchStyle;
  begin
    if not CanDraw then Exit;
    for I := 0 to 1 do
    begin
      Look := Modeler.Model.Style;
      Look.Sections := I = 0;
      Editor.SetStyle(Look);
      Bitmaps[I] := TBitmap.Create;
      Modeler.CopyTo(Bitmaps[I]);
    end;
    Look.Sections := True;
    Editor.SetStyle(Look);
    Wrong := 0;
    for I := 1 to 19 do
      for J := 1 to 9 do
      begin
        Modeler.Camera.Project(Vector3(I * 100, J * 100, Section.Origin.Z), X, Y);
        if Bitmaps[0].Canvas.Pixels[Round(X), Round(Y)] <>
          Bitmaps[1].Canvas.Pixels[Round(X), Round(Y)] then Inc(Wrong);
      end;
    Check(Wrong = 0, Format('%d places of the cut have another color', [Wrong]));
    Bitmaps[0].Free;
    Bitmaps[1].Free;
  end;

  { The symbols are as large in space as in SketchUp. Seen from straight above they are lines
    that go on to the left and to the right of the frame, however far away the camera is. }
  procedure CheckSymbols;
  const
    { A part of how large the box is from corner to corner }
    Radius = 2449.5 * 0.0175;
  var
    Bitmap: TBitmap;
    Before: TSketchCamera;
    Times: Integer;

    { Whether something orange is there }
    function Drawn(X, Y: Double): Boolean;
    var
      PX, PY: Double;
      I, J: Integer;
      C: TColor;
    begin
      Result := False;
      Modeler.Camera.Project(Vector3(X, Y, Section.Origin.Z), PX, PY);
      for I := -1 to 1 do
        for J := -1 to 1 do
        begin
          C := Bitmap.Canvas.Pixels[Round(PX) + I, Round(PY) + J];
          Result := Result or ((C and $FF > 220) and (C shr 16 and $FF < 120));
        end;
    end;

  begin
    if not CanDraw then Exit;
    Before := TakeCamera(Modeler.Camera);
    Bitmap := TBitmap.Create;
    Modeler.Projection := pkParallel;
    for Times := 1 to 2 do
    begin
      Modeler.Camera.LookAt(Vector3(1000, 499, 8000 * Times), Vector3(1000, 500, 0));
      Modeler.Invalidate;
      Modeler.CopyTo(Bitmap);
      SavePicture('section-above-' + IntToStr(Times));
      Check(Drawn(500, -150) and Drawn(500, 1150), 'the sides of the frame');
      Check(Drawn(-150, 300) and Drawn(2150, 300), 'and the other two');
      Check(Drawn(-150 - Radius * 2, -150) and Drawn(2150 + Radius * 2, 1150), 'the symbols');
      Check(not Drawn(-150 - Radius * 3, -150), 'which are not longer');
      Check(not Drawn(-150, -150 - Radius * 2), 'and do not go up and down');
      { Seven parts of a side in its middle, each a fortieth of it }
      if Times = 1 then
        Check(not Drawn(1000 - 57.5, -150) and Drawn(1000, -150) and
          not Drawn(1000 + 57.5, -150), 'dashes');
    end;
    Bitmap.Free;
    PutCamera(Before, Modeler.Camera);
    Modeler.Invalidate;
  end;

  { On the side that is nearest to the camera }
  function OnFrame: TVector3;
  var
    I: Integer;
    P: TVector3;
  begin
    Frame := SectionFrame(Modeler.Model.Sections[0], Modeler.Model.Box);
    Result := Frame[0];
    for I := 0 to 3 do
    begin
      P := Add3(Frame[I], Scale3(Sub3(Frame[(I + 1) and 3], Frame[I]), 0.6));
      if (I = 0) or (Length3(Sub3(P, Modeler.Camera.Eye)) <
        Length3(Sub3(Result, Modeler.Camera.Eye))) then
        Result := P;
    end;
  end;

begin
  Editor := Modeler.Editor;
  Host := Modeler.Widget as THeadlessWidget;
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Editor.BeginStep;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 1000, 0),
    Vector3(0, 1000, 0)], True, False);
  Editor.EndStep;
  Editor.BeginStep;
  Modeler.Model.PushPull(0, 1000 * Modeler.Model.Faces[0].Normal.Z);
  Editor.EndStep;
  Modeler.ZoomExtents;
  Modeler.Tool := stSection;
  Check(Pos('자를', Modeler.ToolHint) > 0, Modeler.ToolHint);
  { On the front, and level with the blue axis }
  Host.UserKey(vkUp, []);
  ClickAt(1000, 0, 600);
  Check(Modeler.Model.NumSections = 1, 'a section plane');
  if Modeler.Model.NumSections <> 1 then Exit;
  Section := Modeler.Model.Sections[0];
  CheckNear(-1, Section.Normal.Z, 1e-9, 'one looks down on the cut');
  CheckNear(600, Section.Origin.Z, 20, 'where it was clicked');
  Check((Section.Name = '단면 1') and (Section.Symbol = '1'), 'its name');
  Check(Section.Selected and (Editor.SelectedSection = 0), 'and it is selected');
  Check(Modeler.Model.ActiveSection = 0, 'and cuts');
  SavePicture('section');
  Modeler.Tool := stSelect;
  ClickAt(1000, 500, 0);
  Check(not Modeler.Model.Sections[0].Selected, 'something else');
  SavePicture('section-active');
  CheckFill;
  CheckSymbols;
  Corner := OnFrame;
  ClickOn(Corner);
  Check(Modeler.Model.Sections[0].Selected, 'selected at its frame');
  DoubleClick(Corner);
  Check(Modeler.Model.ActiveSection = -1, 'a double click switches it off');
  SavePicture('section-off');
  DoubleClick(Corner);
  Check(Modeler.Model.ActiveSection = 0, 'and on');
  Editor.NameSection(0, 'Plan', 'A');
  Check(Modeler.Model.Sections[0].Symbol = 'A', 'another symbol');
  Editor.Undo;
  Check(Modeler.Model.Sections[0].Symbol = '1', 'undone');

  { Moved with its own frame }
  Modeler.Model.SelectNone;
  Modeler.Tool := stMove;
  ClickOn(OnFrame);
  Host.UserKey(vkUp, []);
  Modeler.Camera.Project(OnFrame, X1, Y1);
  Host.Host.MouseMove([], Round(X1), Round(Y1) - 60);
  Enter('200');
  CheckNear(Section.Origin.Z + 200, Modeler.Model.Sections[0].Origin.Z, 0.01, 'moved up');
  Editor.Undo;

  { Stored }
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'section.ask';
  Editor.NameSection(0, '평면', 'P');
  Style := Modeler.Model.Style;
  Style.CutColor := $336699;
  Style.CutLineColor := $112233;
  Style.GuideColor := $445566;
  Style.Faces := fsReal;
  Style.CutFill := False;
  Modeler.Model.Style := Style;
  Modeler.SaveToFile(FileName);
  Modeler.Clear;
  Check(Modeler.Model.NumSections = 0, 'a new model has none');
  Modeler.LoadFromFile(FileName);
  Check(Modeler.Model.NumSections = 1, 'one comes back');
  Check(Modeler.Model.ActiveSection = 0, 'that cuts');
  Check((Modeler.Model.Sections[0].Name = '평면') and
    (Modeler.Model.Sections[0].Symbol = 'P'), 'with its name');
  CheckNear(Section.Origin.Z, Modeler.Model.Sections[0].Origin.Z, 1e-6, 'at its place');
  Check((Modeler.Model.Style.CutColor = $336699) and
    (Modeler.Model.Style.CutLineColor = $112233) and
    (Modeler.Model.Style.GuideColor = $445566) and
    (Modeler.Model.Style.Faces = fsReal) and not Modeler.Model.Style.CutFill,
    'and the look of the cut');
  DeleteFile(FileName);

  Editor.LookAtSection(0);
  CheckNear(-1, Modeler.Camera.Forward.Z, 1e-3, 'looks straight at it');
  SavePicture('section-plan');
  Check(Editor.GroupSection(0), 'a group of the cut');
  Check((Modeler.Model.NumPlaces = 1) and Modeler.Model.Places[0].Selected, 'selected');
  Editor.Undo;

  { A box around everything takes it, too. }
  Modeler.Model.SelectNone;
  Modeler.Tool := stSelect;
  X1 := 5;
  Y1 := 5;
  X2 := Modeler.Width - 5;
  Y2 := Modeler.Height - 5;
  Host.Host.MouseDown(mbLeft, [ssLeft], Round(X1), Round(Y1));
  Host.Host.MouseMove([ssLeft], 300, 300);
  Host.Host.MouseMove([ssLeft], Round(X2), Round(Y2));
  Host.Host.MouseUp(mbLeft, [], Round(X2), Round(Y2));
  Sleep(500);
  Check(Modeler.Model.Sections[0].Selected, 'in a box');
  Modeler.Model.SelectNone;
  Modeler.Tool := stErase;
  ClickOn(OnFrame);
  Check(Modeler.Model.NumSections = 0, 'erased');
  Editor.Undo;
  Check(Modeler.Model.NumSections = 1, 'and back');
  Modeler.Tool := stSelect;
end;

{ A post that goes along a path with a bend, by the mouse and by what is selected }
procedure TestAlong;
var
  Editor: TSketchEditor;
  Style: TAlongStyle;
  X, Y: Double;

  { -1 when there is more than one place }
  function Copies: Integer;
  var
    I, N: Integer;
  begin
    Result := -1;
    N := 0;
    for I := 0 to Modeler.Model.NumPlaces - 1 do
    begin
      if Modeler.Model.Places[I].Dead then Continue;
      Inc(N);
      Result := Length(Modeler.Model.Parts[Modeler.Model.Places[I].Part].Content.Places);
    end;
    if N <> 1 then Result := -1;
  end;

  procedure CheckCopies(Expected: Integer; const What: string);
  begin
    Check(Copies = Expected, Format('%s: %d copies', [What, Copies]));
  end;

  procedure MoveTo(PX, PY, PZ: Double);
  begin
    Modeler.Camera.Project(Vector3(PX, PY, PZ), X, Y);
    (Modeler.Widget as THeadlessWidget).Host.MouseMove([], Round(X), Round(Y));
  end;

begin
  Editor := Modeler.Editor;
  Modeler.Clear;
  Editor.BeginStep;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 60, 0),
    Vector3(0, 60, 0)], True, False);
  Editor.EndStep;
  Editor.BeginStep;
  Modeler.Model.PushPull(0, 900 * Modeler.Model.Faces[0].Normal.Z);
  Modeler.Model.SelectAll;
  Modeler.Model.MakePart(False, 'Post');
  Editor.EndStep;
  Editor.BeginStep;
  Modeler.Model.DrawPath([Vector3(0, 300, 0), Vector3(3000, 300, 0), Vector3(3000, 3000, 0)],
    False, False);
  Modeler.Model.DrawPath([Vector3(3000, 3000, 0), Vector3(3500, 4000, 400)], False, False);
  Modeler.Model.SelectNone;
  Editor.EndStep;
  Modeler.Camera.LookAt(Vector3(-900, -5200, 4200), Vector3(1500, 1200, 0));

  Modeler.Tool := stAlong;
  Check(Pos('그룹이나 컴포넌트', Modeler.ToolHint) > 0, Modeler.ToolHint);
  ClickAt(1500, 300, 0);
  Check(Pos('그룹이나 컴포넌트만', Modeler.ToolHint) > 0, 'an edge is nothing to repeat');
  ClickAt(50, 0, 450);
  Check(Pos('경로가 되는', Modeler.ToolHint) > 0, Modeler.ToolHint);
  MoveTo(1500, 300, 0);
  CheckCopies(8, 'on one edge');
  MoveTo(3000, 1700, 0);
  CheckCopies(15, 'around the corner');
  SavePicture('along-moving');
  MoveTo(1500, 300, 0);
  CheckCopies(8, 'and back');
  (Modeler.Widget as THeadlessWidget).UserKey(vkEscape, []);
  Check((Copies = 0) and (Modeler.Model.NumEdges = 3), 'Esc leaves everything as it was');
  ClickAt(50, 0, 450);
  MoveTo(1500, 300, 0);
  ClickAt(3000, 1700, 0);
  CheckCopies(15, 'after the click');
  Check(Modeler.Model.NumEdges = 1, 'the path is gone, but not the rest of it');
  Check(Editor.SelectedAlong(Style) and (Style.Placing = apWhole) and (Style.Spacing = asGap),
    'selected and known');
  Editor.Undo;
  Check((Copies = 0) and (Modeler.Model.NumEdges = 3), 'one step for Undo');

  { With the path selected it is done at once, and the next one can be chosen. }
  Modeler.Model.SelectAll;
  Style := DefaultAlong;
  Style.Placing := apCorners;
  Editor.AlongStyle := Style;
  Modeler.Tool := stAlong;
  CheckCopies(4, 'at the corners');
  Check(Modeler.Tool = stAlong, 'the tool stays');
  Modeler.Tool := stSelect;
  Check(Editor.SelectedAlong(Style), 'and so does what is selected');
  Style.Placing := apWhole;
  Style.Spacing := asCount;
  Style.Count := 20;
  Style.Leans := True;
  Check(Editor.ChangeAlong(Style) and (Copies = 20), 'twenty');
  SavePicture('along');
  Style.Count := 0;
  Check(not Editor.ChangeAlong(Style) and (Copies = 20), 'none is not possible');
  Editor.Undo;
  CheckCopies(4, 'back to four');
  Modeler.Model.SelectAll;
  Check(Editor.UndoAlong and (Copies = 0) and (Modeler.Model.NumEdges = 3), 'the path again');
  Editor.Undo;
  CheckCopies(4, 'also for Undo');
  Editor.AlongStyle := DefaultAlong;
  Modeler.Tool := stSelect;
end;

{ Letters that are put on a wall and on the ground }
procedure TestLetters;
var
  Style, Found, Old: TLetterStyle;
  Name: string;
  Box: TBox3;
  X, Y: Double;
  Editor: TSketchEditor;

  procedure Prepare(const Text: string);
  begin
    Style.Text := Text;
    try
      Editor.PlaceContent(False, Text, LetterContent(Style));
    except
      on E: ESketchError do WriteLn('Modeler tests: ', E.Message);
    end;
  end;

begin
  Editor := Modeler.Editor;
  Modeler.Clear;
  Editor.BeginStep;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(3000, 0, 0), Vector3(3000, 800, 0),
    Vector3(0, 800, 0)], True, False);
  Editor.EndStep;
  Editor.BeginStep;
  Modeler.Model.PushPull(0, 1500 * Modeler.Model.Faces[0].Normal.Z);
  Editor.EndStep;
  Modeler.Camera.LookAt(Vector3(-600, -4200, 2600), Vector3(1300, -200, 600));
  Style := DefaultLetters;
  Style.Height := 350;
  Style.Thickness := 80;
  Prepare('아띠 Sketch');
  if Modeler.Tool <> stPlace then Exit;
  Check(Pos('놓을 곳', Modeler.ToolHint) > 0, Modeler.ToolHint);
  Modeler.Tool := stLine;
  Check(Modeler.Tool = stLine, 'another tool gives it up');
  Prepare('아띠 Sketch');
  (Modeler.Widget as THeadlessWidget).UserKey(vkEscape, []);
  Check((Modeler.Tool = stSelect) and (Modeler.Model.NumPlaces = 0), 'so does Esc');
  Prepare('아띠 Sketch');
  ClickAt(300, 0, 700);
  Check(Modeler.Model.NumPlaces = 1, 'on the wall');
  if Modeler.Model.NumPlaces <> 1 then Exit;
  Check((Modeler.Tool = stSelect) and Modeler.Model.Places[0].Selected, 'and selected');
  Box := Modeler.Model.PlacedBox(0);
  CheckNear(0, Box.Max.Y, 1e-3, 'its back is at the wall');
  CheckNear(-80, Box.Min.Y, 1e-3, 'it comes out of it');
  Check(Box.Max.X - Box.Min.X > 3 * (Box.Max.Z - Box.Min.Z), 'level');
  Editor.Undo;
  Editor.PlaceLetters(Style);
  ClickAt(300, 0, 700);
  Check(Editor.SelectedLetters(Found) and (Found.Text = Style.Text) and
    (Found.Height = 350) and (Found.Thickness = 80) and (Found.Font.Name = Style.Font.Name),
    'they know what they are made of');
  Box := Modeler.Model.PlacedBox(0);
  Name := GetTempDir + 'letters-test.ask';
  Modeler.SaveToFile(Name);
  Modeler.LoadFromFile(Name);
  DeleteFile(Name);
  Modeler.Camera.LookAt(Vector3(-600, -4200, 2600), Vector3(1300, -200, 600));
  Modeler.Model.SelectPlace(0, True);
  Check(Editor.SelectedLetters(Found), 'also from a file');
  Found.Text := '"글" \ 둘' + #10 + '셋';
  Found.Align := laRight;
  Check(Editor.ChangeLetters(Found) and (Modeler.Model.NumPlaces = 1), 'other ones');
  Check(Editor.SelectedLetters(Old) and (Old.Text = Found.Text) and (Old.Align = laRight),
    'which are remembered');
  CheckNear(Box.Max.Y, Modeler.Model.PlacedBox(0).Max.Y, 1e-3, 'at the same wall');
  CheckNear(Box.Min.X, Modeler.Model.PlacedBox(0).Min.X, 30, 'and place');
  Check(Modeler.Model.PlacedBox(0).Max.X < Box.Max.X, 'they are shorter');
  Editor.Undo;
  CheckNear(Box.Max.X, Modeler.Model.PlacedBox(0).Max.X, 1e-3, 'one step back');
  Modeler.Model.OpenPart(0);
  Modeler.Model.SelectEdge(0, True);
  Editor.EraseSelected;
  Editor.ClosePart;
  Modeler.Model.SelectNone;
  Modeler.Model.SelectPlace(0, True);
  Check(not Editor.SelectedLetters(Found), 'not after a change inside');
  Editor.Undo;
  if Modeler.Model.NumOpen > 0 then Editor.ClosePart;
  Modeler.Model.SelectNone;
  Modeler.Model.SelectPlace(0, True);
  Check(Editor.SelectedLetters(Found), 'but when it is undone');
  Prepare('바닥');
  ClickAt(600, -1200, 0);
  Check(Modeler.Model.NumPlaces = 2, 'on the ground');
  Box := Modeler.Model.PlacedBox(1);
  CheckNear(0, Box.Min.Z, 1e-3, 'above it');
  CheckNear(80, Box.Max.Z, 1e-3, 'as thick as it was made');
  Prepare('보기');
  { Before the click }
  Modeler.Camera.Project(Vector3(1900, -1200, 0), X, Y);
  (Modeler.Widget as THeadlessWidget).Host.MouseMove([], Round(X), Round(Y));
  SavePicture('letters');
  Check(Modeler.Model.NumPlaces = 2, 'only shown');
  Modeler.Tool := stSelect;
  Editor.Undo;
  Check(Modeler.Model.NumPlaces = 1, 'one step back');
end;

procedure TestTerrain;
var
  Editor: TSketchEditor;
  Faces, Count, I: Integer;
  Version: Integer;

  procedure MoveTo(X, Y, Z: Double);
  var
    PX, PY: Double;
  begin
    Modeler.Camera.Project(Vector3(X, Y, Z), PX, PY);
    (Modeler.Widget as THeadlessWidget).Host.MouseMove([], Round(PX), Round(PY));
  end;

  function FindPoint(const Content: TSketchContent; const P: TVector3): Boolean;
  var
    K: Integer;
  begin
    Result := False;
    for K := 0 to High(Content.Points) do
      if Length3(Sub3(Content.Points[K], P)) < 40 then Result := True;
  end;

  function Ground: TSketchContent;
  begin
    Result := Modeler.Model.PartContent(0);
  end;

  procedure Ring(Radius, Z: Double);
  var
    P: TVectors;
    K: Integer;
  begin
    P := nil;
    SetLength(P, 24);
    for K := 0 to 23 do
      P[K] := Vector3(Radius * Cos(K * Pi / 12), Radius * Sin(K * Pi / 12), Z);
    Modeler.Model.DrawPath(P, True, False);
  end;

begin
  Editor := Modeler.Editor;
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Modeler.Camera.LookAt(Vector3(-2000, -9000, 11000), Vector3(5000, 4000, 0));

  { A net of its own size }
  Modeler.Tool := stGrid;
  Check(Modeler.Measure = '1000.0 mm', 'the fields: ' + Modeler.Measure);
  Enter('500');
  ClickAt(0, 0, 0);
  Enter('10000,8000');
  Check(Modeler.Model.NumPlaces = 1, 'ground: ' + Modeler.ToolHint);
  if Modeler.Model.NumPlaces <> 1 then Exit;
  Check(Length(Ground.Points) = 21 * 17, 'its points');
  CheckNear(8000, ContentBox(Ground).Max.Y, 0.01, 'its depth');

  { Turned, side after side, with only whole fields }
  Modeler.Tool := stGrid;
  ClickAt(12000, 1000, 0);
  MoveTo(15120, 5160, 0);
  Check((Modeler.MeasureName = '길이') and (Modeler.Measure = '5000.0 mm'),
    'its first side: ' + Modeler.Measure);
  Enter('2200');
  MoveTo(11000, 5000, 0);
  Check(Modeler.MeasureName = '너비', 'its other side');
  Enter('1000');
  Check(Modeler.Model.NumPlaces = 2, 'more ground: ' + Modeler.ToolHint);
  Check(Length(Modeler.Model.PartContent(1).Points) = 5 * 3, 'of whole fields');
  CheckNear(11200, ContentBox(Modeler.Model.PartContent(1)).Min.X, 20, 'to the left');
  CheckNear(12000 + 2000 * 0.6, ContentBox(Modeler.Model.PartContent(1)).Max.X, 20, 'turned');
  Editor.Undo;
  Check(Modeler.Model.NumPlaces = 1, 'gone again');

  { A hill, by the mouse and by a number }
  Modeler.Tool := stLift;
  Enter('3000');
  MoveTo(6500, 4000, 0);
  SavePicture('terrain-radius');
  ClickAt(6500, 4000, 0);
  MoveTo(6500, 4000, 900);
  CheckNear(900, ContentBox(Ground).Max.Z, 60, 'it follows the mouse');
  SavePicture('terrain-lift');
  Enter('1500');
  CheckNear(1500, ContentBox(Ground).Max.Z, 1, 'a hill');
  ClickAt(6500, 1000, ContentBox(Ground).Min.Z);
  MoveTo(6500, 1000, 300);
  (Modeler.Widget as THeadlessWidget).UserKey(vkEscape, []);
  CheckNear(1500, ContentBox(Ground).Max.Z, 1, 'given up');
  Editor.Undo;
  CheckNear(0, ContentBox(Ground).Max.Z, 0.01, 'undone in one step');
  Editor.Redo;

  { A house on the slope }
  Editor.BeginStep;
  Modeler.Model.SelectNone;
  Modeler.Model.SelectPlace(0, True);
  Modeler.Model.DrawPath([Vector3(2500, 3000, 3000), Vector3(4500, 3000, 3000),
    Vector3(4500, 4500, 3000), Vector3(2500, 4500, 3000)], True, False);
  Modeler.Model.PushPull(0, 1200 * Modeler.Model.Faces[0].Normal.Z);
  Editor.EndStep;
  Modeler.Tool := stStamp;
  Enter('800');
  ClickAt(3500, 3000, 3600);
  Check(Modeler.Model.HasSelection and (Pos('다질', Modeler.ToolHint) > 0), 'the house: ' + Modeler.ToolHint);
  Check(not Modeler.Model.Places[0].Selected, 'and not the ground, which was selected');
  MoveTo(3500, 2000, 0);
  SavePicture('terrain-pads');
  ClickAt(3500, 2000, 0);
  Enter('600');
  Check(Pos('누르', Modeler.ToolHint) > 0, Modeler.ToolHint);
  Faces := 0;
  for I := 0 to High(Ground.Points) do
    with Ground.Points[I] do
      if (X > 2499) and (X < 4501) and (Y > 2999) and (Y < 4501) then
        if Abs(Z - 600) > 25 then Inc(Faces);
  Check(Faces = 0, Format('%d points of the place are not level', [Faces]));
  SavePicture('terrain-stamp');

  { A body that is drawn on the ground, pulled with the ground behind the mouse }
  Editor.BeginStep;
  Modeler.Model.SelectAll;
  Modeler.Model.SelectPlace(0, False);
  Modeler.Model.EraseSelected;
  Modeler.Model.DrawPath([Vector3(250, 5250, 0), Vector3(1750, 5250, 0),
    Vector3(1750, 6750, 0), Vector3(250, 6750, 0)], True, False);
  Editor.EndStep;
  Modeler.Tool := stPushPull;
  ClickAt(1100, 5600, 0);
  ClickAt(1100, 7400, 0);
  Check(Modeler.Model.NumFaces = 6, 'a body on the ground');
  Check(Modeler.Model.Box.Max.Z > 600, 'as high as the mouse');

  { Nothing but the ground is selected. }
  Modeler.Model.SelectNone;
  Modeler.Model.SelectPlace(0, True);
  Modeler.Tool := stDrape;
  ClickAt(8000, 7500, 0);
  Check(Pos('먼저', Modeler.ToolHint) > 0, Modeler.ToolHint);

  { A road from lines above it }
  Editor.BeginStep;
  Modeler.Model.SelectAll;
  Modeler.Model.SelectPlace(0, False);
  Modeler.Model.EraseSelected;
  Modeler.Model.DrawPath([Vector3(-500, 1000, 4000), Vector3(5000, 1500, 4000),
    Vector3(10500, 6500, 4000)], False, False);
  Modeler.Model.SelectAll;
  Modeler.Model.SelectPlace(0, False);
  Editor.EndStep;
  Faces := Length(Ground.Faces);
  Modeler.Tool := stDrape;
  Check(Modeler.Model.HasSelection, 'the lines stay selected');
  Modeler.Model.SelectNone;
  Modeler.Model.SelectEdge(1, True);
  ClickAt(2250, 1250, 4000);
  Check(Modeler.Model.Edges[0].Selected and not Modeler.Model.Edges[1].Selected,
    'another line instead');
  Modeler.Model.SelectEdge(1, True);
  ClickAt(1000, 6500, 0);
  Check(Length(Ground.Faces) > Faces, 'the road is on the ground: ' + Modeler.ToolHint);
  Check(Modeler.Model.NumEdges = 2, 'the lines are still there');
  SavePicture('terrain-drape');

  { One point more, or one that is there }
  Faces := Length(Ground.Faces);
  Count := Length(Ground.Points);
  Modeler.Model.SelectNone;
  Modeler.Tool := stDetail;
  Check(Pos('점을 더할', Modeler.ToolHint) > 0, Modeler.ToolHint);
  ClickAt(8146, 7646, 0);
  MoveTo(8146, 7646, 300);
  Check(Modeler.MeasureName = '높이', 'how high');
  Enter('250');
  Check((Length(Ground.Points) = Count + 1) and (Length(Ground.Faces) = Faces + 2),
    'a point in a triangle');
  Check(FindPoint(Ground, Vector3(8146, 7646, 250)), 'as high as typed');
  ClickAt(8250, 7500, 0);
  Enter('-100');
  Check((Length(Ground.Points) = Count + 2) and (Length(Ground.Faces) = Faces + 4),
    'one on an edge');
  Check(FindPoint(Ground, Vector3(8250, 7500, -100)), 'and down');
  ClickAt(9000, 7500, 0);
  Enter('100');
  Check((Length(Ground.Points) = Count + 2) and FindPoint(Ground, Vector3(9000, 7500, 100)),
    'one that is there');
  for I := 1 to 3 do Editor.Undo;
  Check(Length(Ground.Faces) = Faces, 'as before');

  { Smaller triangles, and an edge the other way }
  Modeler.Model.SelectPlace(0, True);
  Modeler.Tool := stDetail;
  ClickAt(1000, 6500, 0);
  Check(Length(Ground.Faces) > Faces * 2, 'smaller triangles');
  Editor.Undo;
  Check(Length(Ground.Faces) = Faces, 'undone');
  Version := Modeler.Model.Parts[Modeler.Model.Places[0].Part].Version;
  Modeler.Tool := stFlip;
  MoveTo(1260, 6240, 0);
  SavePicture('terrain-flip');
  ClickAt(1260, 6240, 0);
  Check(Modeler.Model.Parts[Modeler.Model.Places[0].Part].Version <> Version, 'turned');
  Check(Length(Ground.Faces) = Faces, 'as many as before');
  ClickAt(-3000, 0, 0);
  Check(Modeler.ToolHint = '지형을 누르세요.', 'nothing is there');

  { From contour lines }
  Modeler.Clear;
  Check(not Editor.MakeTerrain and (Pos('등고선', Modeler.ToolHint) > 0), 'no lines');
  Editor.BeginStep;
  for I := 0 to 4 do Ring(5000 - I * 1000, I * 400);
  Modeler.Model.SelectAll;
  Editor.EndStep;
  Check(Editor.MakeTerrain, 'from contour lines: ' + Modeler.ToolHint);
  Check(Modeler.Model.NumPlaces = 1, 'a group');
  CheckNear(1600, ContentBox(Ground).Max.Z, 0.01, 'as high as the last line');
  Modeler.ZoomExtents;
  SavePicture('terrain-contours');
  Editor.Undo;
  Check(Modeler.Model.NumPlaces = 0, 'and undone');
  Modeler.Clear;
end;

procedure TestFiles;
var
  FileName: string;
  Eye: TVector3;
  Changes: Integer;
  Text: TStringList;
begin
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'modeler.ask';
  Eye := Modeler.Camera.Eye;
  Modeler.SaveToFile(FileName);
  Modeler.Clear;
  Check(Modeler.Model.NumFaces = 0, 'an empty model');
  Check(not Modeler.Model.CanUndo, 'that is really new');
  Modeler.ZoomExtents;
  Modeler.LoadFromFile(FileName);
  CheckNear(1.6e9, Modeler.Model.Volume, 10, 'the model comes back');
  Check(Length3(Sub3(Eye, Modeler.Camera.Eye)) < 1e-6, 'and the camera');
  Changes := Modeler.Model.Changes;
  Text := TStringList.Create;
  try
    Text.Text := 'no model';
    Text.SaveToFile(FileName);
  finally
    Text.Free;
  end;
  try
    Modeler.LoadFromFile(FileName);
    Check(False, 'a damaged file is refused');
  except
    on ESketchError do
      Check(Modeler.Model.Changes = Changes, 'and changes nothing');
  end;
  DeleteFile(FileName);
end;

procedure TestImages;
var
  Bitmap: TBitmap;
  Stream: TBytesStream;
  Data: TBytes;
begin
  Bitmap := TBitmap.Create;
  Stream := TBytesStream.Create;
  try
    Bitmap.SetSize(200, 100);
    Bitmap.SaveToStream(Stream);
    Data := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
    Bitmap.Free;
  end;
  Modeler.Editor.AddDrawing(ReadPicture(Data, 5000));
  Check(Modeler.Model.NumDrawings = 1, 'a plan to be traced');
  CheckNear(5000, Modeler.Model.DrawingBox.Max.X - Modeler.Model.DrawingBox.Min.X, 0.01,
    'as wide as it was told');
end;

{ As in a form that was made in the designer }
procedure TestStreaming;
var
  Stream: TMemoryStream;
  Other: TSketchModeler;
begin
  Modeler.Tool := stCircle;
  Modeler.ShowFigure := False;
  Stream := TMemoryStream.Create;
  Other := TSketchModeler.Create(nil);
  try
    Check(Other.ShowFigure and (Other.Tool = stSelect), 'what is there without the designer');
    Stream.WriteComponent(Modeler);
    Stream.Position := 0;
    Stream.ReadComponent(Other);
    Check(Other.Tool = stCircle, 'the tool is stored');
    Check(not Other.ShowFigure, 'and that there is no person');
  finally
    Other.Free;
    Stream.Free;
  end;
end;

{ A picture of another size than the view has }
{ The smallest and the largest X of the paths on a page }
procedure PathEnds(const Page: string; out Low_, High_: Double; out Most: Double);
var
  Lines, Words: TStringList;
  I, J: Integer;
  X, W: Double;
  Dots: TFormatSettings;
begin
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Low_ := 1e9;
  High_ := -1e9;
  Most := 0;
  Lines := TStringList.Create;
  Words := TStringList.Create;
  Lines.Text := Page;
  Words.Delimiter := ' ';
  for I := 0 to Lines.Count - 1 do
    if Pos('path stroke', Lines[I]) = 1 then
    begin
      Words.DelimitedText := StringReplace(Lines[I], ':', '', []);
      if TryStrToFloat(Words[3], W, Dots) then Most := Max(Most, W);
      for J := 4 to Words.Count - 2 do
        if ((Words[J] = 'M') or (Words[J] = 'L')) and TryStrToFloat(Words[J + 1], X, Dots) then
        begin
          Low_ := Min(Low_, X);
          High_ := Max(High_, X);
        end;
    end;
  Words.Free;
  Lines.Free;
end;

procedure TestPrint;
var
  Print: TSketchPrinter;
  Headless: THeadlessBackend;
  Left, Right, Most: Double;
  Bitmap: TBitmap;
begin
  Headless := THeadlessBackend(Backend);
  Modeler.Clear;
  Modeler.Model.BeginChange;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 2000, 0),
    Vector3(0, 2000, 0)], True, False);
  Modeler.Model.EndChange;
  Modeler.Model.BeginChange;
  Modeler.Model.PushPull(0, 1500);
  Modeler.Model.EndChange;
  Modeler.ModelChanged;
  Modeler.SetStandardView(svFront);
  Modeler.Camera.Projection := pkParallel;
  Modeler.CameraChanged;
  Modeler.ZoomExtents;
  Print := TSketchPrinter.Create(nil);
  Bitmap := TBitmap.Create;
  try
    try
      Print.Prepare;
      Check(False, 'nothing to print');
    except
      on ESketchError do Check(True, '');
    end;
    Print.Modeler := Modeler;
    Print.Contents := pcLines;
    Print.Title := '상자';
    Printer.Orientation := poLandscape;
    Print.Scale := 20;
    Print.Prepare;
    Check(Print.HasScale and (Print.PageCount = 1) and (Print.UsedScale = 20), 'one sheet');
    CheckNear(271.6, Print.PageWidth, 0.1, 'an A4 sheet across');
    CheckNear(1500 / (Print.PageHeight - 2), Print.FittingScale, 0.01, 'the scale that fits');
    Check(Print.Print, 'printed');
    Check(Headless.PrintTitle = '상자', 'the title');
    Check(Length(Headless.PrintedPages) = 1, 'one page');
    PathEnds(Headless.PrintedPages[0], Left, Right, Most);
    { 2 m are 100 mm there, in the middle, with 600 dots to an inch. }
    CheckNear(100, (Right - Left) / 600 * 25.4, 0.02, 'as long as the scale says');
    CheckNear(Printer.PageWidth / 2, (Left + Right) / 2, 1, 'in the middle');
    CheckNear(0.25 / 25.4 * 600, Most, 0.02, 'the outline');

    Print.Scale := 2;
    Check(Print.Print, 'printed on several sheets');
    Check((Print.Columns = 4) and (Print.Rows = 5) and (Length(Headless.PrintedPages) = 20),
      Format('%d x %d sheets', [Print.Columns, Print.Rows]));
    PathEnds(Headless.PrintedPages[4], Left, Right, Most);
    { The left edge of the box, on the first sheet of the second row }
    CheckNear((4 * Print.PageWidth - 1000) / 2 / 25.4 * 600, Left, 1.5, 'where it begins');
    PathEnds(Headless.PrintedPages[5], Left, Right, Most);
    Check(Right < Left, 'an empty sheet inside');
    Print.Scale := 0.01;
    try
      Print.Print;
      Check(False, 'too many sheets');
    except
      on E: ESketchError do Check(Pos('종이가', E.Message) = 1, E.Message);
    end;
    Check(not Printer.Printing, 'nothing was begun');

    Print.Scale := 0;
    Modeler.Camera.Projection := pkPerspective;
    Modeler.Camera.LookAt(Vector3(-5000, -7000, 6000), Vector3(1000, 1000, 500));
    Modeler.CameraChanged;
    Print.Prepare;
    Check(not Print.HasScale and (Print.UsedScale = 0) and (Print.PageCount = 1),
      'one sheet with perspective');
    Headless.CancelPrinting := True;
    Check(not Print.Print, 'canceled');
    Headless.CancelPrinting := False;

    if CanDraw then
    begin
      Print.Contents := pcPicture;
      Print.Prepare;
      Check(Print.PageCount = 1, 'a picture on one sheet');
      Check(Print.Print and (Pos('bitmap', Headless.PrintedPages[0]) > 0), 'and printed');
      Modeler.Camera.Projection := pkParallel;
      Modeler.CameraChanged;
      Print.Prepare;
      Left := Modeler.Camera.UnitsPerPixel(Modeler.Camera.Target);
      CheckNear(Max(800 * Left / Print.PageWidth, 600 * Left / Print.PageHeight),
        Print.FittingScale, 1e-6, 'the scale of the picture');
      Print.Scale := Print.FittingScale / 2;
      Print.Prepare;
      Check(Print.Columns * Print.Rows > 1, 'twice as large');
      Bitmap.SetSize(543, 369);
      Print.DrawPage(Bitmap.Canvas, 0, Rect(0, 0, 543, 369));
    end;
    Print.Modeler := nil;
  finally
    Bitmap.Free;
    Print.Free;
    Printer.Orientation := poPortrait;
  end;
end;

procedure TestPicture;
var
  Large, Normal: TBitmap;
  Folder: string;
  Page: TPageOptions;
  X, Y, Same, Thinnest: Integer;
  P, Q: PByte;
  Runs: string;
begin
  Modeler.Clear;
  Modeler.Model.BeginChange;
  Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 2000, 0),
    Vector3(0, 2000, 0)], True, False);
  Modeler.Model.EndChange;
  Modeler.Model.BeginChange;
  Modeler.Model.PushPull(0, 1500);
  Modeler.Model.EndChange;
  Modeler.ModelChanged;
  Modeler.Camera.LookAt(Vector3(-5000, -7000, 6000), Vector3(1000, 1000, 500));
  Modeler.CameraChanged;
  { Files of other programs }
  Folder := IncludeTrailingPathDelimiter(ParamStr(1));
  Modeler.ExportModel(Folder + 'box.glb');
  Modeler.SaveToFile(Folder + 'box.ask');
  Page := DefaultPage;
  Modeler.ExportPlot(Folder + 'box.pdf', Page);
  Check(FileExists(Folder + 'box.pdf'), 'a plan');
  Modeler.ImportModel(Folder + 'box.glb');
  Modeler.ImportModel(Folder + 'box.ask');
  Check(Modeler.Model.NumPlaces = 2, 'two more boxes');
  Check(Modeler.Model.Places[1].Selected and not Modeler.Model.Places[0].Selected,
    'the last one is selected');
  Modeler.Editor.Undo;
  Modeler.Editor.Undo;
  Check((Modeler.Model.NumPlaces = 0) and (Modeler.Model.NumFaces = 6), 'undone one by one');
  Modeler.Camera.LookAt(Vector3(-5000, -7000, 6000), Vector3(1000, 1000, 500));
  Modeler.CameraChanged;
  if not CanDraw then Exit;
  Modeler.ExportPicture(Folder + 'box.png', 1000, 800);
  Modeler.ExportPicture(Folder + 'box.jpg', 1000, 800);
  Check(FileExists(Folder + 'box.png') and FileExists(Folder + 'box.jpg'), 'pictures');
  Large := TBitmap.Create;
  Normal := TBitmap.Create;
  try
    Check(Modeler.CopyTo(Normal), 'the view');
    Modeler.Model.SelectAll;
    Modeler.ModelChanged;
    Check(Modeler.Editor.TakePicture(Large, 2400, 1200), 'a large picture');
    Large.SaveToFile(ParamStr(1) + '/large.bmp');
    Check((Large.Width = 2400) and (Large.Height = 1200), 'with its size');
    Check((Modeler.Camera.ViewWidth = 800) and (Modeler.Camera.ViewHeight = 600),
      'the view has its own again');
    Check(Modeler.Model.HasSelection, 'what was selected still is');
    { Twice as large, and wider at both sides. The selection is not seen there. }
    Same := 0;
    for Y := 0 to 59 do
      for X := 0 to 79 do
      begin
        P := Normal.ScanLine[Y * 10 + 5];
        Inc(P, (X * 10 + 5) * 4);
        Q := Large.ScanLine[Y * 20 + 11];
        Inc(Q, (400 + X * 20 + 11) * 4);
        if (Abs(P[0] - Q[0]) < 12) and (Abs(P[1] - Q[1]) < 12) and (Abs(P[2] - Q[2]) < 12) then
          Inc(Same);
      end;
    Check(Same > 4800 * 0.97, Format('it shows the same: %d of 4800', [Same]));
    Check(not Modeler.Editor.TakePicture(Large, 20000, 100), 'too wide');
    Check(not Modeler.CopyTo(Large, -1, 100), 'no size');
    Modeler.Model.SelectNone;
    Modeler.ModelChanged;
    Check(Modeler.CopyTo(Large), 'the view once more');
    Same := 0;
    for Y := 0 to Normal.Height - 1 do
      if CompareMem(Normal.ScanLine[Y], Large.ScanLine[Y], Normal.Width * 4) then Inc(Same);
    Check(Same = Normal.Height, 'which is as it was');
    { Eight times as large. Faces must not cover half of the lines around them. }
    Check(Modeler.Editor.TakePicture(Large, 6400, 4800), 'a very large picture');
    Runs := '';
    X := 0;
    Q := Large.ScanLine[2400];
    Thinnest := MaxInt;
    while X < Large.Width do
    begin
      Same := 0;
      while (X < Large.Width) and (Q[0] < 70) and (Q[1] < 70) and (Q[2] < 70) do
      begin
        Inc(Same);
        Inc(X);
        Inc(Q, 4);
      end;
      if Same > 2 then
      begin
        Runs := Runs + ' ' + IntToStr(Same);
        Thinnest := Min(Thinnest, Same);
      end;
      Inc(X);
      Inc(Q, 4);
    end;
    Check((Thinnest >= 7) and (Thinnest < 12), 'lines as thick as inside:' + Runs);
  finally
    Normal.Free;
    Large.Free;
  end;
end;

{ Faces are darker where others are near them. }
procedure TestCorners;
var
  Bitmap: TBitmap;
  Style: TSketchStyle;
  Middle, Corner, Shade: Integer;

  function BrightAt(X, Y, Z: Double): Integer;
  var
    Left, Top: Double;
  begin
    Modeler.Camera.Project(Vector3(X, Y, Z), Left, Top);
    Result := LongWord(Bitmap.Canvas.Pixels[Round(Left), Round(Top)]) and $FF;
  end;

  procedure Take(const Name: string);
  begin
    Modeler.Editor.SetStyle(Style);
    if not CanDraw then Exit;
    Modeler.ModelChanged;
    Modeler.CopyTo(Bitmap);
    SavePicture('corners-' + Name);
    Middle := BrightAt(1000, 300, 0);
    Corner := BrightAt(1000, 1970, 0);
  end;

  procedure CheckDark(Dark: Boolean; const What: string);
  begin
    Check(not CanDraw or ((Middle - Corner > 20) = Dark), Format('%s: %d and %d', [What,
      Middle, Corner]));
  end;

begin
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Bitmap := TBitmap.Create;
  try
    { A floor and a wall behind it }
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 2000, 0),
      Vector3(0, 2000, 0)], True, False);
    Modeler.Model.DrawPath([Vector3(0, 2000, 0), Vector3(2000, 2000, 0),
      Vector3(2000, 2000, 1500), Vector3(0, 2000, 1500)], True, False);
    Modeler.Model.EndChange;
    Style := DefaultStyle;
    Style.Axes := False;
    Style.Edges := False;
    Style.Profiles := False;
    Modeler.Camera.LookAt(Vector3(1000, -3000, 3000), Vector3(1000, 1000, 300));
    Modeler.CameraChanged;
    Take('off');
    CheckDark(False, 'as before');
    Shade := Middle;
    Style.Corners.Shown := True;
    Style.Corners.Distance := 500;
    Take('on');
    CheckDark(True, 'dark in the corner');
    Check(not CanDraw or (Abs(Middle - Shade) <= 1), 'but not far from it');
    Shade := Corner;
    Style.Corners.Strength := 0.5;
    Take('half');
    Check(not CanDraw or (Corner > Shade + 10) and (Corner < Middle - 10), 'half as dark');
    Style.Corners.Strength := 0;
    Take('none');
    CheckDark(False, 'nothing');
    Style.Corners.Strength := 1;
    Style.XRay := True;
    Take('xray');
    CheckDark(False, 'not when one sees through all');
    Style.XRay := False;
    Modeler.Projection := pkParallel;
    Take('parallel');
    CheckDark(True, 'also without perspective');
    Modeler.Projection := pkPerspective;
    Style.Cuts := True;
    Style.Fog.Shown := True;
    Style.Fog.First := 100000;
    Style.Fog.Last := 200000;
    Take('fog');
    CheckDark(True, 'and before fog');
  finally
    Bitmap.Free;
    Modeler.Clear;
    Modeler.Editor.SetStyle(DefaultStyle);
    Modeler.ShowFigure := True;
  end;
end;

{ Edges in the color of their material }
procedure TestEdgeColors;
var
  Bitmap: TBitmap;
  Style: TSketchStyle;
  Material: TSketchMaterial;
  Own, Free: Integer;

  { How much the reddest place near a point has more red than blue, less than 0 for green }
  function RedAt(X, Y, Z: Double): Integer;
  var
    Left, Top: Double;
    I, J, Red: Integer;
    Color: LongWord;
  begin
    Result := 0;
    if not CanDraw then Exit;
    Modeler.Camera.Project(Vector3(X, Y, Z), Left, Top);
    for I := -2 to 2 do
      for J := -2 to 2 do
      begin
        Color := LongWord(Bitmap.Canvas.Pixels[Round(Left) + I, Round(Top) + J]);
        Red := Integer(Color and $FF) - Integer(Color shr 8 and $FF);
        if Abs(Red) > Abs(Result) then Result := Red;
      end;
  end;

  procedure Take(const Name: string);
  begin
    Modeler.ModelChanged;
    if not CanDraw then Exit;
    Modeler.CopyTo(Bitmap);
    SavePicture('edge-colors-' + Name);
  end;

begin
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Bitmap := TBitmap.Create;
  try
    with Modeler.Model do
    begin
      BeginChange;
      Material := Default(TSketchMaterial);
      Material.Opacity := 1;
      Material.Name := 'Red';
      Material.Color := $0000FF;
      AddMaterial(Material);
      Material.Name := 'Green';
      Material.Color := $00C000;
      AddMaterial(Material);
      DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0)], False, False);
      DrawPath([Vector3(0, 500, 0), Vector3(1000, 500, 0)], False, False);
      SelectAll;
      MakePart(True, 'Lines');
      SelectNone;
      DrawPath([Vector3(0, 1000, 0), Vector3(1000, 1000, 0)], False, False);
      DrawPath([Vector3(0, 1500, 0), Vector3(1000, 1500, 0)], False, False);
      EndChange;
    end;
    Style := DefaultStyle;
    Style.Axes := False;
    Style.Ground := False;
    Style.Sky := False;
    Style.GroundColor := $FFFFFF;
    Modeler.Editor.SetStyle(Style);
    Modeler.Camera.LookAt(Vector3(500, -1000, 3000), Vector3(500, 750, 0));
    Modeler.CameraChanged;
    { A selected edge is painted with a click on it. }
    Own := 0;
    if Modeler.Model.Points[Modeler.Model.Edges[0].A].Y > 1200 then Own := 1;
    Free := 1 - Own;
    Modeler.Editor.Brush := Modeler.Model.Materials[1];
    Modeler.Tool := stPaint;
    ClickAt(500, 1000, 0);
    Check(Modeler.Model.Edges[Own].Paint = 0, 'a line that is not selected stays');
    Modeler.Model.SelectEdge(Own, True);
    ClickAt(500, 1000, 0);
    Check((Modeler.Model.Edges[Own].Paint = 1) and (Modeler.Model.Edges[Free].Paint = 0),
      'one that is selected is painted');
    Modeler.Tool := stSelect;
    Modeler.Model.SelectNone;
    Take('same');
    Check(Abs(RedAt(500, 1000, 0)) < 20, 'all in the color of the style');
    Style.EdgeColors := ecMaterial;
    Modeler.Editor.SetStyle(Style);
    Take('material');
    Check(not CanDraw or (RedAt(500, 1000, 0) > 60), 'an edge in its own color');
    Check((Abs(RedAt(500, 1500, 0)) < 20) and (Abs(RedAt(500, 500, 0)) < 20),
      'and those without one as before');
    Modeler.Model.BeginChange;
    Modeler.Model.PaintPlace(0, 2);
    Modeler.Model.EndChange;
    Take('group');
    Check(not CanDraw or (RedAt(500, 500, 0) < -40), 'the color of the group');
    Material := Modeler.Model.Materials[2];
    Material.Color := $0000FF;
    Modeler.Model.BeginChange;
    Modeler.Model.ChangeMaterial(2, Material);
    Modeler.Model.EndChange;
    Take('changed');
    Check(not CanDraw or (RedAt(500, 500, 0) > 60), 'the new color of the material');
    Check(Modeler.Model.OpenPart(0), 'opened');
    Take('open');
    Check(not CanDraw or (RedAt(500, 500, 0) > 60), 'also inside of the group');
    Modeler.Model.ClosePart;
    Modeler.Model.SelectNone;
    Style.EdgeColors := ecSame;
    Modeler.Editor.SetStyle(Style);
    Take('back');
    Check((Abs(RedAt(500, 1000, 0)) < 20) and (Abs(RedAt(500, 500, 0)) < 20), 'all alike again');
  finally
    Bitmap.Free;
    Modeler.Clear;
    Modeler.Editor.SetStyle(DefaultStyle);
    Modeler.ShowFigure := True;
  end;
end;

{ That one sees through the nearest face last, and the rims of round surfaces }
procedure TestSeeThrough;
var
  Bitmap: TBitmap;
  Style: TSketchStyle;
  Material: TSketchMaterial;
  Content: TSketchContent;
  Drawn: Integer;

  function ColorAt(const P: TVector3; Down: Integer = 0): LongWord;
  var
    X, Y: Double;
  begin
    Modeler.Camera.Project(P, X, Y);
    Result := LongWord(Bitmap.Canvas.Pixels[Round(X), Round(Y) + Down]);
  end;

  { How much more blue than red is at a point }
  function BlueAt(X, Y: Double): Integer;
  begin
    Result := Integer(ColorAt(Vector3(X, Y, 0)) shr 16 and $FF) -
      Integer(ColorAt(Vector3(X, Y, 0)) and $FF);
  end;

  function DarkAt(const P: TVector3): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := -6 to 6 do
      if ColorAt(P, I) and $FF < 128 then Inc(Result);
  end;

  procedure Take(const Name: string);
  begin
    Modeler.ModelChanged;
    Modeler.CopyTo(Bitmap);
    SavePicture('see-through-' + Name);
  end;

  procedure AddBoard(X, Z: Double; Color: Integer);
  begin
    Modeler.Model.DrawPath([Vector3(X, 0, Z), Vector3(X + 1000, 0, Z),
      Vector3(X + 1000, 1000, Z), Vector3(X, 1000, Z)], True, False);
    Modeler.Model.PaintFace(Modeler.Model.NumFaces - 1, Color, False);
    Modeler.Model.PaintFace(Modeler.Model.NumFaces - 1, Color, True);
  end;

  { Three boards next to each other, as a part of one round surface }
  procedure AddRoof(Height: Double);
  var
    I: Integer;
  begin
    Modeler.Clear;
    Modeler.Model.BeginChange;
    for I := 0 to 2 do
      Modeler.Model.DrawPath([Vector3(I * 400, 0, Ord(I > 0) * Height),
        Vector3(I * 400 + 400, 0, Ord(I < 2) * Height),
        Vector3(I * 400 + 400, 1000, Ord(I < 2) * Height),
        Vector3(I * 400, 1000, Ord(I > 0) * Height)], True, False);
    Modeler.Model.SelectAll;
    Modeler.Model.MakePart(False, 'Roof');
    Modeler.Model.SelectNone;
    Content := Modeler.Model.Parts[Modeler.Model.Places[0].Part].Content;
    Content.Edges := Copy(Content.Edges);
    for I := 0 to High(Content.Edges) do
    begin
      Content.Edges[I].Soft := True;
      Content.Edges[I].Smooth := True;
    end;
    Modeler.Model.ReplaceContent(0, Content);
    Modeler.Model.EndChange;
  end;

begin
  if not CanDraw then Exit;
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Bitmap := TBitmap.Create;
  try
    Style := DefaultStyle;
    Style.Axes := False;
    Style.Ground := False;
    Style.Sky := False;
    Style.GroundColor := $FFFFFF;
    Modeler.Editor.SetStyle(Style);
    Modeler.Model.BeginChange;
    Material := Default(TSketchMaterial);
    Material.Opacity := 0.5;
    Material.Name := 'Red';
    Material.Color := $0000FF;
    Modeler.Model.AddMaterial(Material);
    Material.Name := 'Blue';
    Material.Color := $FF0000;
    Modeler.Model.AddMaterial(Material);
    { Each material is in one mesh, so that these cannot be drawn one mesh after the other. }
    AddBoard(0, 0, 1);
    AddBoard(0, 100, 2);
    AddBoard(1500, 0, 2);
    AddBoard(1500, 100, 1);
    Modeler.Model.EndChange;
    Modeler.Projection := pkParallel;
    Modeler.Camera.LookAt(Vector3(1250, 499, 4000), Vector3(1250, 500, 0));
    Modeler.CameraChanged;
    Take('above');
    Check(BlueAt(500, 500) > 30, 'blue is above red');
    Check(BlueAt(2000, 500) < -30, 'red is above blue');
    Modeler.Camera.LookAt(Vector3(1250, 499, -4000), Vector3(1250, 500, 0));
    Modeler.CameraChanged;
    Take('below');
    Check(BlueAt(500, 500) < -30, 'the other way round from below');
    Check(BlueAt(2000, 500) > 30, 'both of them');

    AddRoof(300);
    Modeler.Camera.LookAt(Vector3(600, 0, 4000), Vector3(600, 500, 0));
    Modeler.CameraChanged;
    Take('no rim');
    Check(DarkAt(Vector3(600, 0, 300)) = 0, 'no rim without outlines');
    Style.Profiles := True;
    Modeler.Editor.SetStyle(Style);
    Take('rim');
    Drawn := DarkAt(Vector3(600, 0, 300));
    Check((Drawn > 0) and (Drawn < 5), 'a round surface has a rim');
    AddRoof(3);
    Take('flat');
    Check(DarkAt(Vector3(600, 0, 3)) = 0, 'a flat one does not');
  finally
    Bitmap.Free;
    Modeler.Clear;
    Modeler.Editor.SetStyle(DefaultStyle);
    Modeler.Projection := pkPerspective;
    Modeler.ShowFigure := True;
  end;
end;

{ A picture with other colors: how far they go depends on what it counts as. }
procedure TestRecolor;

  function Recolored(Average: LongWord): LongWord;
  var
    Bitmap: TBitmap;
  begin
    Bitmap := TBitmap.Create;
    try
      Bitmap.PixelFormat := pf32bit;
      Bitmap.SetSize(4, 4);
      Bitmap.Canvas.Brush.Color := TColor($3C3532);
      Bitmap.Canvas.FillRect(Rect(0, 0, 4, 4));
      RecolorPicture(Bitmap, $FFE1D4, rcShift, Average);
      Result := LongWord(Bitmap.Canvas.Pixels[1, 1]);
    finally
      Bitmap.Free;
    end;
  end;

  procedure CheckColor(Red, Green, Blue: Integer; Color: LongWord; const What: string);
  begin
    Check((Abs(Integer(Color and $FF) - Red) < 3) and
      (Abs(Integer(Color shr 8 and $FF) - Green) < 3) and
      (Abs(Integer(Color shr 16 and $FF) - Blue) < 3), What + ' ' + IntToHex(Color, 6));
  end;

begin
  CheckColor(212, 225, 255, Recolored(0), 'to the color of the material');
  CheckColor(214, 219, 255, Recolored($3B3530), 'from the color that SketchUp has kept');
end;

{ How thick outlines are, what the shadow on the ground covers, and the color of guides }
procedure TestOutlines;
var
  Bitmap: TBitmap;
  Style: TSketchStyle;
  Shadows: TSketchShadows;
  Sun, Spot: TVector3;

  function ColorAt(const P: TVector3; Down: Integer): LongWord;
  var
    X, Y: Double;
  begin
    Modeler.Camera.Project(P, X, Y);
    Result := LongWord(Bitmap.Canvas.Pixels[Round(X), Round(Y) + Down]);
  end;

  { How many pixels are dark above and below a point }
  function DarkAt(const P: TVector3): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := -12 to 12 do
      if ColorAt(P, I) and $FF < 128 then Inc(Result);
  end;

  procedure Take(const Name: string);
  begin
    Modeler.ModelChanged;
    if not CanDraw then Exit;
    Modeler.CopyTo(Bitmap);
    SavePicture('outlines-' + Name);
  end;

  { How many of the 24 pixels below the origin are red }
  function RedBelow: Integer;
  var
    I: Integer;
    Color: LongWord;
  begin
    Result := 0;
    for I := 10 to 33 do
    begin
      { Part of it can be in the next column. }
      Color := ColorAt(Vector3(0, 0, 0), I) and ColorAt(Vector3(-4, 0, 0), I);
      Check(Color and $FF > 240, 'red');
      if Color shr 8 and $FF < 200 then Inc(Result);
    end;
  end;

  procedure CheckDark(Least, Most: Integer; const P: TVector3; const What: string);
  begin
    if CanDraw then Check(InRange(DarkAt(P), Least, Most), What + Format(' %d', [DarkAt(P)]));
  end;

begin
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Bitmap := TBitmap.Create;
  try
    with Modeler.Model do
    begin
      BeginChange;
      DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 1000, 0),
        Vector3(0, 1000, 0)], True, False);
      PushPull(0, 1000 * Faces[0].Normal.Z);
      EndChange;
    end;
    Style := DefaultStyle;
    Style.Axes := False;
    Style.Ground := False;
    Style.Sky := False;
    Style.GroundColor := $FFFFFF;
    Style.Profiles := True;
    Style.ProfileWidth := 9;
    Modeler.Editor.SetStyle(Style);
    { The upper edge at the front ends the box, because the camera is a bit lower. }
    Modeler.Camera.LookAt(Vector3(500, -3000, 500), Vector3(500, 0, 500));
    Modeler.CameraChanged;
    Take('perspective');
    CheckDark(4, 6, Vector3(500, 0, 1000), 'the half over the face is hidden');
    Modeler.Projection := pkParallel;
    Modeler.CameraChanged;
    Take('parallel');
    CheckDark(8, 10, Vector3(500, 0, 1000), 'but not without perspective');

    { A wall that ends the picture, and stands on a floor that goes on below it }
    Modeler.Clear;
    with Modeler.Model do
    begin
      BeginChange;
      DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 0, 1000),
        Vector3(0, 0, 1000)], True, False);
      DrawPath([Vector3(0, 0, 1000), Vector3(1000, 0, 1000), Vector3(1000, 1000, 1000),
        Vector3(0, 1000, 1000)], True, False);
      EndChange;
    end;
    Modeler.Editor.SetStyle(Style);
    Modeler.Projection := pkPerspective;
    Modeler.Camera.LookAt(Vector3(500, -3000, 800), Vector3(500, 0, 800));
    Modeler.CameraChanged;
    Take('two faces');
    CheckDark(4, 9, Vector3(500, 0, 1000), 'an outline between two faces');
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 1000), Vector3(1000, 0, 1000),
      Vector3(1000, 700, 1700), Vector3(0, 700, 1700)], True, False);
    Modeler.Model.EndChange;
    Check(Modeler.Model.NumFaces = 3, 'three faces');
    Take('three faces');
    CheckDark(1, 3, Vector3(500, 0, 1000), 'none where three faces meet');

    { Ends of lines that are thicker, but not in a curve }
    Modeler.Clear;
    Style.Profiles := False;
    Style.Ends := 8;
    Modeler.Editor.SetStyle(Style);
    Modeler.Projection := pkParallel;
    with Modeler.Model do
    begin
      BeginChange;
      DrawPath([Vector3(0, 0, 1000), Vector3(1000, 0, 1000)], False, False);
      DrawPath([Vector3(0, 0, 600), Vector3(500, 0, 600), Vector3(1000, 0, 600)], False, True);
      EndChange;
    end;
    Take('ends');
    CheckDark(1, 2, Vector3(500, 0, 1000), 'thin in the middle');
    CheckDark(3, 4, Add3(Vector3(0, 0, 1000), Scale3(Modeler.Camera.Right,
      Modeler.Camera.UnitsPerPixel(Vector3(0, 0, 1000)) * 4)), 'thicker at the end');
    CheckDark(1, 2, Add3(Vector3(500, 0, 600), Scale3(Modeler.Camera.Right,
      Modeler.Camera.UnitsPerPixel(Vector3(0, 0, 600)) * 4)), 'not in a curve');
    Style.Ends := 0;

    { A board throws its shadow over one that is below the ground. }
    Modeler.Clear;
    with Modeler.Model do
    begin
      BeginChange;
      DrawPath([Vector3(0, 0, 1000), Vector3(1000, 0, 1000), Vector3(1000, 1000, 1000),
        Vector3(0, 1000, 1000)], True, False);
      DrawPath([Vector3(-4000, -4000, -500), Vector3(4000, -4000, -500),
        Vector3(4000, 4000, -500), Vector3(-4000, 4000, -500)], True, False);
      EndChange;
    end;
    Shadows := DefaultShadows;
    Shadows.Shown := True;
    Modeler.Editor.SetShadows(Shadows);
    Style.GroundColor := $FF0000;
    Style.Profiles := False;
    Style.FrontColor := $FFFFFF;
    Style.BackColor := $FFFFFF;
    Modeler.Editor.SetStyle(Style);
    Modeler.Projection := pkParallel;
    Modeler.Camera.LookAt(Vector3(500, 499, 6000), Vector3(500, 500, 0));
    Modeler.CameraChanged;
    Take('ground shadow');
    Sun := SunDirection(Shadows);
    Spot := Sub3(Vector3(500, 500, 1000), Scale3(Sun, 1000 / Sun.Z));
    if CanDraw then
    begin
      Check((ColorAt(Spot, 0) and $FF < 40) and (ColorAt(Spot, 0) shr 16 > 60),
        'the shadow is on the ground');
      Spot := Vector3(500, -900, 0);
      Check(ColorAt(Spot, 0) and $FF > 100, 'what is beside it can be seen');
    end;
    Shadows.Shown := False;
    Modeler.Editor.SetShadows(Shadows);

    { A guide in the color of the style }
    Modeler.Clear;
    Style.GroundColor := $FFFFFF;
    Style.GuideColor := $0000FF;
    Modeler.Editor.SetStyle(Style);
    Modeler.Model.BeginChange;
    Modeler.Model.AddGuide(NewGuide(Vector3(0, 0, 0), Vector3(0, 1, 0), True));
    Modeler.Model.EndChange;
    Modeler.Camera.LookAt(Vector3(0, -1, 4000), Vector3(0, 0, 0));
    Modeler.CameraChanged;
    Take('guide');
    if CanDraw then
      CheckNear(12, RedBelow, 4, 'half of the guide is drawn');
  finally
    Bitmap.Free;
    Modeler.Clear;
    Modeler.Editor.SetStyle(DefaultStyle);
    Modeler.Projection := pkPerspective;
    Modeler.ShowFigure := True;
  end;
end;

{ Fog, pictures on the screen, the ground far away, and what throws shadows }
procedure TestSurroundings;
var
  Bitmap: TBitmap;
  Style: TSketchStyle;
  Shadows: TSketchShadows;
  Red: TBytes;
  FileName: string;
  Fogged: TSketchScene;
  Scene, Plain: LongWord;

  function RedPicture(Half: Boolean = False): TBytes;
  var
    Picture: TBitmap;
    Stream: TBytesStream;
  begin
    Picture := TBitmap.Create;
    Stream := TBytesStream.Create;
    try
      Picture.SetSize(20, 20);
      Picture.Canvas.Brush.Color := clRed;
      Picture.Canvas.FillRect(Rect(0, 0, 20, 20));
      Picture.Canvas.Brush.Color := clBlue;
      if Half then Picture.Canvas.FillRect(Rect(10, 0, 20, 20));
      Picture.SaveToStream(Stream);
      Result := Copy(Stream.Bytes, 0, Stream.Size);
    finally
      Stream.Free;
      Picture.Free;
    end;
  end;

  { Red, green and blue from a quarter of the width on, and white below the middle }
  function AroundPicture: TBytes;
  var
    Picture: TBitmap;
    Stream: TBytesStream;
    I: Integer;
  begin
    Picture := TBitmap.Create;
    Stream := TBytesStream.Create;
    try
      Picture.SetSize(800, 400);
      for I := 0 to 3 do
      begin
        Picture.Canvas.Brush.Color := TColor($FF shl (I * 8) shr 8);
        Picture.Canvas.FillRect(Rect(I * 200, 0, I * 200 + 200, 200));
      end;
      Picture.Canvas.Brush.Color := clWhite;
      Picture.Canvas.FillRect(Rect(0, 200, 800, 400));
      Picture.SaveToStream(Stream);
      Result := Copy(Stream.Bytes, 0, Stream.Size);
    finally
      Stream.Free;
      Picture.Free;
    end;
  end;

  { Light that is the same everywhere, or red light from the right half }
  function LightPicture(Light: Byte; OnlyRed: Boolean = False): TBytes;
  const
    Head = '#?RADIANCE'#10#10'-Y 16 +X 32'#10;
  var
    I, Part, Start: Integer;
  begin
    Start := Length(Head);
    Result := nil;
    SetLength(Result, Start + 16 * 32 * 4);
    for I := 1 to Start do Result[I - 1] := Ord(Head[I]);
    for I := 0 to 16 * 32 - 1 do
    begin
      for Part := 0 to 2 do
        if not OnlyRed or (Part = 0) and (I and 31 >= 16) then
          Result[Start + I * 4 + Part] := Light;
      Result[Start + I * 4 + 3] := 129;
    end;
  end;

  procedure Take(const Name: string);
  begin
    if not CanDraw then Exit;
    Modeler.ModelChanged;
    Modeler.CopyTo(Bitmap);
    SavePicture('around-' + Name);
  end;

  function ColorAt(const P: TVector3): LongWord;
  var
    X, Y: Double;
  begin
    if not CanDraw then Exit(0);
    Modeler.Camera.Project(P, X, Y);
    Result := LongWord(Bitmap.Canvas.Pixels[Round(X), Round(Y)]) and $FFFFFF;
  end;

  function PixelAt(X, Y: Integer): LongWord;
  begin
    Result := LongWord(Bitmap.Canvas.Pixels[X, Y]) and $FFFFFF;
  end;

  procedure CheckColor(Wanted, Found: LongWord; Tolerance: Integer; const What: string);
  var
    I: Integer;
    Same: Boolean;
  begin
    Same := True;
    for I := 0 to 2 do
      if Abs(Integer(Wanted shr (I * 8) and $FF) - Integer(Found shr (I * 8) and $FF)) >
        Tolerance then Same := False;
    Check(not CanDraw or Same, Format('%s: expected %.6x, got %.6x', [What, Wanted, Found]));
  end;

  procedure ShadeBoard(Casts, Receives: TShadeChange);
  begin
    Modeler.Model.SelectAll;
    Modeler.Editor.BeginStep;
    Modeler.Model.ShadeSelected(Casts, Receives);
    Modeler.Editor.EndStep;
    Modeler.Model.SelectNone;
  end;

begin
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Bitmap := TBitmap.Create;
  try
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 2000, 0),
      Vector3(0, 2000, 0)], True, False);
    Modeler.Model.EndChange;
    Style := DefaultStyle;
    Style.Axes := False;
    Modeler.Editor.SetStyle(Style);
    Modeler.Camera.LookAt(Vector3(1000, -3000, 4000), Vector3(1000, 1000, 0));
    Modeler.CameraChanged;
    Take('plain');
    Plain := ColorAt(Vector3(1000, 1000, 0));
    { The middle of the face is 5657 away. }
    Style.Fog.Shown := True;
    Style.Fog.OwnColor := True;
    Style.Fog.Color := $0000FF;
    Style.Fog.First := 1657;
    Style.Fog.Last := 9657;
    Modeler.Editor.SetStyle(Style);
    Take('fog');
    CheckColor((Plain and $FEFEFE) shr 1 + $00007F, ColorAt(Vector3(1000, 1000, 0)), 3,
      'half in the fog');
    CheckColor($0000FF, PixelAt(400, 3), 0, 'nothing else far away');
    CheckColor($0000FF, PixelAt(3, 597), 0, 'and no ground');
    Style.Fog.Last := 3000;
    Modeler.Editor.SetStyle(Style);
    Take('thick fog');
    CheckColor($0000FF, ColorAt(Vector3(1000, 1000, 0)), 0, 'all in the fog');
    Style.Fog.First := -1;
    Style.Fog.Last := -1;
    Modeler.Editor.SetStyle(Style);
    Take('fog around the model');
    CheckColor((Plain and $FEFEFE) shr 1 + $00007F, ColorAt(Vector3(1000, 1000, 0)), 3,
      'from where the model begins to its end');
    Style.Fog.Shown := False;

    { A picture all around. Along the red axis it looks to the middle, and to the left is
      what is left of it. }
    Style.SkyPicture := AroundPicture;
    Modeler.Projection := pkPerspective;
    Modeler.Editor.SetStyle(Style);
    Modeler.Camera.LookAt(Vector3(0, 0, 5000), Vector3(1000, 0, 5000));
    Modeler.CameraChanged;
    Take('around');
    CheckColor($0000FF, PixelAt(200, 200), 3, 'red at the left');
    CheckColor($00FF00, PixelAt(600, 200), 3, 'green at the right');
    CheckColor($FFFFFF, PixelAt(200, 400), 3, 'white below');
    Style.SkyTurn := 90;
    Modeler.Editor.SetStyle(Style);
    Take('around turned');
    CheckColor($00FF00, PixelAt(200, 200), 3, 'turned to the left');
    { With light in it. It is never quite white, and turns the same way. }
    Style.SkyPicture := LightPicture(128, True);
    Style.SkyTurn := 0;
    Modeler.Editor.SetStyle(Style);
    Take('light around');
    CheckColor(0, PixelAt(200, 200), 0, 'dark at the left');
    CheckColor(186, PixelAt(600, 200), 2, 'red at the right');
    Style.SkyTurn := 90;
    Style.SkyPower := 2;
    Modeler.Editor.SetStyle(Style);
    Take('light around turned');
    CheckColor(212, PixelAt(200, 200), 2, 'turned to the left, and brighter');
    Style.SkyTurn := 0;
    Style.SkyPower := 1;
    Modeler.Camera.LookAt(Vector3(1000, 1000, 5000), Vector3(1000, 1001, 0));
    Modeler.CameraChanged;

    { It lights faces with softer light. The numbers are those of SketchUp. }
    Style.FrontColor := $808080;
    Style.BackColor := $808080;
    Style.SkyPicture := LightPicture(128);
    Style.Faces := fsReal;
    Modeler.Editor.SetStyle(Style);
    Take('light');
    CheckColor($818181, ColorAt(Vector3(1000, 1000, 0)), 2, 'as bright as its color');
    Style.LightPower := 2;
    Modeler.Editor.SetStyle(Style);
    Take('more light');
    CheckColor($B1B1B1, ColorAt(Vector3(1000, 1000, 0)), 2, 'twice as much');
    Style.LightPower := 1;
    Style.SkyUse := suPicture;
    Modeler.Editor.SetStyle(Style);
    Take('only a picture');
    CheckColor($808080, ColorAt(Vector3(1000, 1000, 0)), 2, 'light from the camera');
    Style.SkyUse := suLight;
    Modeler.Editor.SetStyle(Style);
    Take('only light');
    CheckColor($818181, ColorAt(Vector3(1000, 1000, 0)), 2, 'the light is there');
    CheckColor(ColorToRGB(TColor(Style.GroundColor)), PixelAt(3, 597), 2, 'but the ground, too');
    { The sun is where the picture has it, and comes on top. In the shadow of nothing it is
      as bright as the light that it brings. }
    Style.SkyUse := suBoth;
    Style.SkyPicture := LightPicture(0);
    Style.SunInSky := True;
    Style.SunAcross := 0.25;
    Style.SunUp := 1;
    Modeler.Editor.SetStyle(Style);
    Shadows := Modeler.Model.Shadows;
    Shadows.Shown := True;
    Modeler.Editor.SetShadows(Shadows);
    Take('sun in the picture');
    CheckColor($757575, ColorAt(Vector3(1000, 1000, 0)), 4, 'light of the sun');
    Style.SunUp := -0.5;
    Modeler.Editor.SetStyle(Style);
    Take('sun below the ground');
    CheckColor(0, ColorAt(Vector3(1000, 1000, 0)), 0, 'night');
    Shadows.Shown := False;
    Modeler.Editor.SetShadows(Shadows);
    Style.SunInSky := False;
    Style.Faces := fsTextured;
    Style.FrontColor := DefaultStyle.FrontColor;
    Style.BackColor := DefaultStyle.BackColor;
    Style.SkyPicture := nil;
    Modeler.Camera.LookAt(Vector3(1000, -3000, 4000), Vector3(1000, 1000, 0));
    Modeler.CameraChanged;

    { Pictures on the screen }
    Red := RedPicture;
    Style.Marks := [NewMark('red', Red)];
    Modeler.Editor.SetStyle(Style);
    Take('behind');
    CheckColor($0000FF, PixelAt(400, 3), 0, 'over the sky');
    CheckColor($0000FF, PixelAt(3, 597), 0, 'and the ground');
    CheckColor(Plain, ColorAt(Vector3(1000, 1000, 0)), 0, 'but behind the model');
    Style.Marks := Copy(Style.Marks);
    Style.Marks[0].Behind := False;
    Style.Marks[0].Layout := mlPlace;
    Style.Marks[0].Position := 8;
    Style.Marks[0].Scale := 0.5;
    Style.Marks[0].Opacity := 0.5;
    Check(not SameStyle(Style, Modeler.Model.Style), 'another style');
    Style.Marks[0].Behind := True;
    Modeler.Editor.SetStyle(Style);
    Take('corner behind');
    CheckColor(Style.GroundColor, PixelAt(490, 590), 0, 'left of it');
    { It is as high as the half of the picture, and has its own shape. }
    CheckColor((Style.GroundColor and $FEFEFE) shr 1 + $00007F, PixelAt(510, 590), 2,
      'half of it is seen');
    Style.Marks := Copy(Style.Marks);
    Style.Marks[0].Behind := False;
    Style.Marks[0].Position := 4;
    Modeler.Editor.SetStyle(Style);
    Take('in front');
    CheckColor((Plain and $FEFEFE) shr 1 + $00007F, PixelAt(400, 300), 2, 'over the model');
    Style.Marks := Copy(Style.Marks);
    Style.Marks[0].Layout := mlTile;
    Style.Marks[0].Opacity := 1;
    Modeler.Editor.SetStyle(Style);
    Take('tiles');
    CheckColor($0000FF, PixelAt(3, 3), 0, 'everywhere');
    CheckColor($0000FF, PixelAt(797, 597), 0, 'also here');
    Style.Marks := Copy(Style.Marks);
    Style.Marks[0].Image := RedPicture(True);
    Style.Marks[0].Scale := 1;
    Modeler.Editor.SetStyle(Style);
    Take('tiles of two colors');
    CheckColor($0000FF, PixelAt(5, 10), 2, 'from the left');
    CheckColor($FF0000, PixelAt(15, 10), 2, 'as large as the picture');
    CheckColor($0000FF, PixelAt(25, 10), 2, 'and again');
    Style.Marks := [NewMark('damaged', [1, 2, 3])];
    Modeler.Editor.SetStyle(Style);
    Take('damaged');
    CheckColor(Plain, ColorAt(Vector3(1000, 1000, 0)), 0, 'one that cannot be read');

    { All of it is in the file, and a scene has it on its own. }
    Style.Marks := [NewMark('red', Red), NewMark('red', Red)];
    Style.Marks[1].Layout := mlPlace;
    Style.Marks[1].KeepShape := True;
    Style.Marks[1].Scale := 0.25;
    Style.Fog.Shown := True;
    Style.Fog.First := 1234;
    Style.Corners.Shown := True;
    Style.Corners.Distance := 321;
    Style.Corners.Strength := 0.25;
    Style.CutWidth := 5;
    Style.GroundHaze := 40;
    Style.Ground := False;
    Modeler.Editor.SetStyle(Style);
    Modeler.Editor.BeginStep;
    Fogged := Default(TSketchScene);
    Fogged.Name := 'with fog';
    Fogged.View := DefaultView;
    Fogged.View.Style := Style;
    Modeler.Model.AddScene(1, Fogged);
    Modeler.Editor.EndStep;
    Modeler.Editor.SetStyle(DefaultStyle);
    ShadeBoard(scOff, scOff);
    FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'around.ask';
    Modeler.SaveToFile(FileName);
    Modeler.LoadFromFile(FileName);
    Check(SameStyle(DefaultStyle, Modeler.Model.Style), 'the usual style comes back');
    with Modeler.Model.Scenes[1].View.Style do
    begin
      Check(Fog.Shown and Fog.OwnColor and (Fog.Color = $0000FF), 'the fog of the scene');
      Check((Fog.First = 1234) and (Fog.Last = -1), 'where it is');
      Check(Corners.Shown and (Corners.Distance = 321) and (Corners.Strength = 0.25),
        'its dark corners');
      Check((CutWidth = 5) and (GroundHaze = 40) and not Ground, 'the ground');
      Check((Length(Marks) = 2) and (Marks[0].Layout = mlStretch) and Marks[1].KeepShape and
        (Marks[1].Layout = mlPlace) and (Marks[1].Scale = 0.25), 'two pictures');
      Check((Length(Marks) = 2) and (Pointer(Marks[0].Image) = Pointer(Marks[1].Image)) and
        (Length(Marks[0].Image) = Length(Red)), 'with one file');
    end;
    Check(Modeler.Model.Faces[0].Paint.NoCast and Modeler.Model.Faces[0].Paint.NoReceive,
      'a face without shadows');
    { A scene does not have what only the view has. }
    Modeler.Editor.BeginStep;
    Fogged.View.Style := DefaultStyle;
    Modeler.Model.AddScene(2, Fogged);
    Modeler.Editor.EndStep;
    Style.Extensions := 3;
    Style.HiddenEdges := True;
    Style.EdgeColors := ecAxis;
    Style.Strokes := HandStrokes(0);
    Modeler.Editor.SetStyle(Style);
    Modeler.SaveToFile(FileName);
    Modeler.LoadFromFile(FileName);
    Check(Modeler.Model.Style.Strokes.Items <> nil, 'the view has lines by hand');
    Check(SameStyle(DefaultStyle, Modeler.Model.Scenes[2].View.Style), 'the scene has not');
    Modeler.Editor.SetStyle(DefaultStyle);
    DeleteFile(FileName);

    { Far away the ground has the color of the horizon. }
    Style := DefaultStyle;
    Style.Axes := False;
    Style.GroundColor := $000000;
    Style.SkyColor := $000000;
    Style.GroundHaze := 100;
    Modeler.Editor.SetStyle(Style);
    Modeler.Camera.LookAt(Vector3(1000, -3000, 1000), Vector3(1000, 1000, 1000));
    Modeler.CameraChanged;
    Modeler.Projection := pkPerspective;
    Take('haze');
    Scene := HorizonColor(0);
    if CanDraw then
    begin
      CheckColor(Scene, PixelAt(5, 301), 30, 'the ground at the horizon');
      Check(PixelAt(5, 595) and $FF < 60, 'and near the camera');
    end;

    { A board above the ground }
    Modeler.Projection := pkParallel;
    Modeler.Clear;
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 1000), Vector3(2000, 0, 1000),
      Vector3(2000, 2000, 1000), Vector3(0, 2000, 1000)], True, False);
    Modeler.Model.EndChange;
    Style := DefaultStyle;
    Style.Axes := False;
    Modeler.Editor.SetStyle(Style);
    Shadows := DefaultShadows;
    Shadows.Shown := True;
    Modeler.Editor.SetShadows(Shadows);
    Modeler.Camera.LookAt(Vector3(1000, 1000, 9000), Vector3(1000, 1001, 0));
    Modeler.CameraChanged;
    Take('shadow');
    Plain := ColorAt(Sub3(Vector3(1000, 1900, 1000), Scale3(SunDirection(Shadows),
      1000 / SunDirection(Shadows).Z)));
    Check(not CanDraw or (Plain and $FF < Style.GroundColor and $FF - 20), 'a shadow');
    { It covers a picture that is behind the model. }
    Style.Marks := [NewMark('red', RedPicture)];
    Style.Marks[0].Behind := True;
    Modeler.Editor.SetStyle(Style);
    Take('shadow over a picture');
    CheckColor(Plain, ColorAt(Sub3(Vector3(1000, 1900, 1000), Scale3(SunDirection(Shadows),
      1000 / SunDirection(Shadows).Z))), 1, 'as without it');
    CheckColor($0000FF, PixelAt(3, 3), 0, 'the picture beside it');
    Style.Marks := nil;
    Modeler.Editor.SetStyle(Style);
    ShadeBoard(scOff, scKeep);
    Take('no shadow');
    CheckColor(Style.GroundColor, ColorAt(Sub3(Vector3(1000, 1900, 1000),
      Scale3(SunDirection(Shadows), 1000 / SunDirection(Shadows).Z))), 1, 'none any more');
    Check(not Modeler.Model.Faces[0].Paint.NoReceive, 'the other one stays');
    Modeler.Editor.Undo;
    Check(not Modeler.Model.Faces[0].Paint.NoCast, 'undone');
    { For a group it counts for all that is inside, also when it is taken apart. }
    Modeler.Model.SelectAll;
    Modeler.Editor.BeginStep;
    Modeler.Model.MakePart(True, '');
    Modeler.Editor.EndStep;
    ShadeBoard(scOff, scOff);
    Take('no shadow of a group');
    CheckColor(Style.GroundColor, ColorAt(Sub3(Vector3(1000, 1900, 1000),
      Scale3(SunDirection(Shadows), 1000 / SunDirection(Shadows).Z))), 1, 'nor of a group');
    Modeler.Model.SelectAll;
    Modeler.Editor.BeginStep;
    Modeler.Model.ExplodeSelected;
    Modeler.Editor.EndStep;
    Check((Modeler.Model.NumFaces = 1) and Modeler.Model.Faces[0].Paint.NoCast and
      Modeler.Model.Faces[0].Paint.NoReceive, 'taken apart');
  finally
    Bitmap.Free;
    Modeler.Clear;
  end;
end;

{ Edges that look as if they were drawn by hand }
procedure TestStrokes;

  function CirclePoints: TVectors;
  var
    I: Integer;
  begin
    SetLength(Result, 24);
    for I := 0 to 23 do
      Result[I] := Vector3(1000 + 500 * Cos(I * Pi / 12), 500 + 500 * Sin(I * Pi / 12), 0);
  end;

var
  Axes: TPlace3;
  Bitmap: TBitmap;
  Style: TSketchStyle;
  Strokes: TSketchStrokes;
  FileName: string;
  I: Integer;

  { A picture that is black, or is so on its left side only }
  function Black(Wide, Part: Integer): TBytes;
  var
    Picture: TBitmap;
    Stream: TBytesStream;
  begin
    Picture := TBitmap.Create;
    Stream := TBytesStream.Create;
    try
      Picture.SetSize(Wide, 8);
      Picture.Canvas.Brush.Color := clWhite;
      Picture.Canvas.FillRect(Rect(0, 0, Wide, 8));
      Picture.Canvas.Brush.Color := clBlack;
      Picture.Canvas.FillRect(Rect(0, 0, Part, 8));
      Picture.SaveToStream(Stream);
      Result := Copy(Stream.Bytes, 0, Stream.Size);
    finally
      Stream.Free;
      Picture.Free;
    end;
  end;

  procedure Use(const Items: array of TSketchStroke; Width: Integer; Least: Double = 0;
    Full: Double = 0);
  var
    I: Integer;
  begin
    Strokes := Default(TSketchStrokes);
    Strokes.Name := 'test';
    Strokes.Width := Width;
    Strokes.Least := Least;
    Strokes.Full := Full;
    SetLength(Strokes.Items, Length(Items));
    for I := 0 to High(Items) do
      Strokes.Items[I] := Items[I];
    Style.Strokes := Strokes;
  end;

  function Stroke(Long, Part: Integer): TSketchStroke;
  begin
    Result.Long := Long;
    Result.Image := Black(Long, Part);
  end;

  procedure Take(const Name: string);
  begin
    Modeler.Editor.SetStyle(Style);
    if not CanDraw then Exit;
    Modeler.ModelChanged;
    Modeler.CopyTo(Bitmap);
    SavePicture('strokes-' + Name);
  end;

  { How many pixels are dark from (X, Y) on, to the right or down, of the next 40, where 20
    are before the point }
  function DarkAt(const P: TVector3; Down: Boolean): Integer;
  var
    X, Y: Double;
    I: Integer;
    Color: LongWord;
  begin
    Result := 0;
    if not CanDraw then Exit;
    Modeler.Camera.Project(P, X, Y);
    for I := -20 to 19 do
    begin
      if Down then
        Color := Bitmap.Canvas.Pixels[Round(X), Round(Y) + I]
      else
        Color := Bitmap.Canvas.Pixels[Round(X) + I, Round(Y)];
      if Color and $FF < 100 then Inc(Result);
    end;
  end;

  procedure CheckDark(Wanted: Integer; const P: TVector3; Down: Boolean; const What: string);
  begin
    if CanDraw then CheckNear(Wanted, DarkAt(P, Down), 1, What);
  end;

  procedure CheckColor(Wanted: TColor; const P: TVector3; const What: string);
  var
    X, Y: Double;
  begin
    if not CanDraw then Exit;
    Modeler.Camera.Project(P, X, Y);
    Check(Bitmap.Canvas.Pixels[Round(X), Round(Y)] = Wanted, What);
  end;

begin
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Bitmap := TBitmap.Create;
  try
    Modeler.Projection := pkParallel;
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 1000, 0),
      Vector3(0, 1000, 0)], True, False);
    Modeler.Model.EndChange;
    Modeler.Camera.LookAt(Vector3(1000, 499, 4000), Vector3(1000, 500, 0));
    Modeler.CameraChanged;
    Style := DefaultStyle;
    Style.Axes := False;
    Style.Sky := False;
    Style.Profiles := False;
    Style.Extensions := 0;
    Use([Stroke(64, 64), Stroke(512, 512)], 8);
    Take('black');
    CheckDark(8, Vector3(500, 0, 0), True, 'as thick as the picture');
    CheckDark(8, Vector3(0, 500, 0), False, 'also upwards');
    Style.Profiles := True;
    Style.ProfileWidth := 4;
    Take('outline');
    CheckDark(10, Vector3(500, 0, 0), True, 'an outline is a bit thicker');
    Style.Edges := False;
    Take('only outlines');
    CheckDark(10, Vector3(500, 0, 0), True, 'without other edges');
    Style.Edges := True;
    Style.Profiles := False;

    { The picture for long lines is the one that counts, and all of it is on the edge. }
    Use([Stroke(64, 64), Stroke(512, 256)], 8);
    Take('half');
    if CanDraw then
      Check((DarkAt(Vector3(500, 0, 0), True) = 8) <> (DarkAt(Vector3(1500, 0, 0), True) = 8),
        'one half of the edge');
    Style.Extensions := 20;
    Use([Stroke(512, 512)], 8);
    Take('longer');
    CheckDark(40, Vector3(2000, 0, 0), False, 'goes on behind its end');
    Style.Extensions := 0;
    Use([Stroke(512, 512)], 8, 0.9, 1);
    Take('left out');
    CheckDark(0, Vector3(500, 0, 0), True, 'too short');
    Strokes.Items := Copy(Strokes.Items);
    Strokes.Items[0].Image := [1, 2, 3];
    Style.Strokes := Strokes;
    Take('damaged');
    if CanDraw then
      Check(DarkAt(Vector3(500, 0, 0), True) in [1, 2], 'plain lines without pictures');

    { The edges of a circle are one stroke. }
    Modeler.Clear;
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath(CirclePoints, True, True);
    Modeler.Model.EndChange;
    Use([Stroke(512, 256)], 8);
    Take('circle');
    if CanDraw then
    begin
      Check((DarkAt(Vector3(1000, 1000, 0), True) >= 7) <>
        (DarkAt(Vector3(1000, 0, 0), True) >= 7), 'half of the circle');
      Check((DarkAt(Vector3(1354, 854, 0), True) >= 7) <>
        (DarkAt(Vector3(646, 146, 0), True) >= 7), 'and not of its lines');
    end;

    { A face behind an edge that is drawn after it does not hide its outer half. }
    Modeler.Clear;
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(500, 200, 500), Vector3(1500, 200, 500),
      Vector3(1500, 800, 500), Vector3(500, 800, 500)], True, False);
    Modeler.Model.SelectAll;
    Modeler.Model.MakePart(True, 'above');
    Modeler.Model.SelectNone;
    Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 1000, 0),
      Vector3(0, 1000, 0)], True, False);
    for I := 0 to Modeler.Model.NumFaces - 1 do
      Modeler.Model.SelectFace(I, True);
    Modeler.Model.MakePart(True, 'below');
    Modeler.Model.SelectNone;
    Modeler.Model.EndChange;
    Use([Stroke(512, 512)], 8);
    Take('two groups');
    CheckDark(8, Vector3(1000, 200, 500), True, 'both halves of the edge');

    { What is there to choose from }
    Modeler.Clear;
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath(CirclePoints, True, True);
    Modeler.Model.EndChange;
    Modeler.Model.BeginChange;
    Modeler.Model.PushPull(0, 600);
    Modeler.Model.EndChange;
    Modeler.Camera.LookAt(Vector3(-2000, -3000, 2600), Vector3(1000, 500, 200));
    Modeler.CameraChanged;
    Style.Extensions := 6;
    Style.Profiles := True;
    for I := 0 to NumHandStrokes - 1 do
    begin
      Style.Strokes := HandStrokes(I);
      Check(Style.Strokes.Name = HandStrokeName(I), 'its name');
      Check(FindHandStrokes(Style.Strokes.Name) = I, 'found by its name');
      Check(SameStrokes(HandStrokes(I), HandStrokes(I)), 'made once');
      Take(Format('hand-%d', [I + 1]));
    end;
    Check(FindHandStrokes('another') < 0, 'not one of them');

    FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'strokes.ask';
    Modeler.SaveToFile(FileName);
    Modeler.Editor.SetStyle(DefaultStyle);
    Check(Modeler.Model.Style.Strokes.Items = nil, 'plain lines');
    Modeler.LoadFromFile(FileName);
    Strokes := Modeler.Model.Style.Strokes;
    with HandStrokes(NumHandStrokes - 1) do
    begin
      Check((Strokes.Name = Name) and (Strokes.Width = Width) and
        (Length(Strokes.Items) = Length(Items)), 'from the file');
      CheckNear(Least, Strokes.Least, 1e-9, 'what is left out');
      CheckNear(Full, Strokes.Full, 1e-9, 'what is lighter');
      for I := 0 to Min(High(Items), High(Strokes.Items)) do
        Check((Strokes.Items[I].Long = Items[I].Long) and
          (Length(Strokes.Items[I].Image) = Length(Items[I].Image)) and
          CompareMem(@Strokes.Items[I].Image[0], @Items[I].Image[0], Length(Items[I].Image)),
          'every picture');
    end;
    DeleteFile(FileName);
    Modeler.Editor.SetStyle(DefaultStyle);

    { Near edges are thicker, and edges along an axis have its color. }
    Modeler.Clear;
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 1000, 0),
      Vector3(0, 1000, 0)], True, False);
    Modeler.Model.DrawPath([Vector3(500, 200, 1000), Vector3(1500, 200, 1000),
      Vector3(1500, 800, 1000), Vector3(500, 700, 1000)], True, False);
    Modeler.Model.EndChange;
    Modeler.Camera.LookAt(Vector3(1000, 499, 4000), Vector3(1000, 500, 0));
    Modeler.CameraChanged;
    Style.Strokes := Default(TSketchStrokes);
    Style.Extensions := 0;
    Style.Profiles := False;
    Take('plain');
    CheckDark(1, Vector3(1000, 200, 1000), True, 'all lines are alike');
    Style.NearWidth := 10;
    Take('near');
    CheckDark(5, Vector3(1000, 200, 1000), True, 'a near edge is thicker');
    CheckDark(1, Vector3(1000, 0, 0), True, 'and one that is far away is not');
    Style.NearWidth := 20;
    Style.EdgeColors := ecAxis;
    Take('axes');
    CheckColor($0000FF, Vector3(1000, 200, 1000), 'red along the red axis');
    CheckColor($00FF00, Vector3(500, 450, 1000), 'green along the green one');
    CheckColor(TColor(Style.EdgeColor), Vector3(1000, 750, 1000), 'another one keeps its color');
    Axes := NoPlace3;
    Axes.X := Vector3(0, 1, 0);
    Axes.Y := Vector3(-1, 0, 0);
    Modeler.Editor.PlaceAxes(Axes);
    Take('turned axes');
    CheckColor($00FF00, Vector3(1000, 200, 1000), 'green along the green axis that was turned');
    CheckColor($0000FF, Vector3(500, 450, 1000), 'red along the red one');
    Modeler.Editor.MoveAxes(Vector3(100, 0, 50), Vector3(0, 0, -90));
    CheckNear(1, Modeler.Model.Axes.X.X, 1e-9, 'turned back');
    CheckNear(100, Modeler.Model.Axes.Origin.Y, 1e-9, 'moved along the red axis');
    CheckNear(50, Modeler.Model.Axes.Origin.Z, 1e-9, 'and along the blue one');
    Modeler.Editor.Undo;
    CheckNear(0, Modeler.Model.Axes.Origin.Z, 1e-9, 'undone in one step');
    Modeler.Editor.ResetAxes;
  finally
    Bitmap.Free;
  end;
end;

procedure TestTagList;
var
  List: TSketchTagList;
  Model: TSketchModel;
  Context: TRecordingContext;
  Watcher: TWatcher;
  Before: LongWord;
  Rows: Integer;

  function Names: string;
  begin
    Result := List.Items.CommaText;
  end;

  { In the middle of a row, so far from the left }
  procedure Press(Row, X: Integer);
  begin
    with List.ItemRect(Row) do
      (List.Widget as THeadlessWidget).Host.MouseDown(mbLeft, [ssLeft], X,
        (Top + Bottom) div 2);
  end;

  procedure Release(Row, X: Integer);
  var
    Y: Integer;
  begin
    if Row < List.Count then
      Y := (List.ItemRect(Row).Top + List.ItemRect(Row).Bottom) div 2
    else
      Y := List.ItemRect(List.Count - 1).Bottom + 5;
    (List.Widget as THeadlessWidget).Host.MouseMove([ssLeft], X, Y);
    (List.Widget as THeadlessWidget).Host.MouseUp(mbLeft, [], X, Y);
  end;

begin
  Modeler.Clear;
  Model := Modeler.Model;
  List := TSketchTagList.Create(Form);
  List.Parent := Form;
  List.SetBounds(0, 0, 200, 300);
  Check(List.Count = 0, 'nothing without a model');
  Model.BeginChange;
  Model.AddTag('A');
  Model.AddTag('B');
  Model.EndChange;
  List.Modeler := Modeler;
  Check(Names = 'A,B', 'two tags');
  Press(1, 8);
  Release(1, 8);
  Check(Model.Tags[2].Hidden and not List.Checked[1] and (List.ChosenTag = 2),
    'the box hides a tag');
  Press(1, 8);
  Release(1, 8);
  Check(not Model.Tags[2].Hidden, 'and shows it');
  { The box at the right has its color. }
  Watcher := TWatcher.Create;
  try
    List.OnPickColor := Watcher.PickColor;
    Watcher.Color := clNone;
    Before := Model.Tags[2].Color;
    Press(1, 180);
    Release(1, 180);
    Check((Watcher.Changes = 1) and (Model.Tags[2].Color = Before), 'no other color');
    Watcher.Color := clRed;
    Press(1, 180);
    Release(1, 180);
    Check((Model.Tags[2].Color = $FF) and (List.ChosenTag = 2) and
      (Model.Tags[1].Color <> $FF), 'a red tag');
    Modeler.Editor.Undo;
    Check(Model.Tags[2].Color = Before, 'and undone');
    List.UpdateTags;
  finally
    List.OnPickColor := nil;
    Watcher.Free;
  end;

  Model.BeginChange;
  Model.AddTagFolder('F');
  Model.AddTagFolder('G');
  Model.EndChange;
  List.UpdateTags;
  Check((Names = 'F,G,A,B') and (List.ChosenTag = 2) and (List.ItemIndex = 3),
    'folders come first');
  { Into a folder }
  Press(3, 60);
  Release(0, 60);
  Check((Names = 'F,B,G,A') and (Model.Tags[2].Folder = 1) and (List.ChosenTag = 2),
    'a tag is dragged');
  Press(0, 60);
  Release(2, 60);
  Check((Names = 'G,F,B,A') and (Model.TagFolders[1].Folder = 2) and
    (List.Rows[2].Depth = 2), 'a folder, too');
  { What is painted while it is dragged }
  Press(3, 60);
  (List.Widget as THeadlessWidget).Host.MouseMove([ssLeft], 60, List.ItemRect(1).Top + 5);
  Context := TRecordingContext.Create;
  try
    (List.Widget as THeadlessWidget).Host.Paint(Context);
    Check((Pos('G', Context.Log.Text) > 0) and
      (Pos('B', Context.Log.Text) > Pos('F', Context.Log.Text)), 'the names are painted');
  finally
    Context.Free;
  end;
  Release(3, 60);
  Check(Names = 'G,F,B,A', 'and stays where it was');
  Press(0, 60);
  Release(1, 60);
  Check(Model.TagFolders[2].Folder = 0, 'but not into itself');
  Modeler.SaveToFile(ParamStr(1) + '/folders.ask');
  Press(0, 9);
  Release(0, 9);
  Check((Names = 'G,A') and Model.TagFolders[2].Closed, 'the triangle closes it');
  Press(0, 22);
  Release(0, 22);
  Check(Model.TagFolders[2].Hidden and Model.IsOff(2) and not Model.IsOff(1) and
    not Model.Tags[2].Hidden, 'a folder hides all in it');
  Rows := List.Count;
  Check(List.ChosenFolder = 2, 'the folder is chosen');
  List.ChooseTag(2);
  Check((List.Count > Rows) and (List.ChosenTag = 2) and not Model.TagFolders[2].Closed,
    'what is chosen can be seen');
  { Out of all folders }
  Press(2, 70);
  Release(4, 70);
  Check((Names = 'G,F,A,B') and (Model.Tags[2].Folder = 0), 'and out');
  Model.Undo;
  List.UpdateTags;
  Check(Model.Tags[2].Folder = 1, 'which is one step');
  List.ChooseFolder(1);
  (List.Widget as THeadlessWidget).UserKey(vkLeft, []);
  Check(Model.TagFolders[1].Closed and (Names = 'G,F,A'), 'closed with a key');
  (List.Widget as THeadlessWidget).UserKey(vkRight, []);
  Check(not Model.TagFolders[1].Closed, 'and opened');
  { Something chosen that cannot be seen any more must not make another tag the chosen one. }
  List.ChooseTag(2);
  Model.CloseTagFolder(2, True);
  List.UpdateTags;
  Check((Names = 'G,A') and (List.ChosenTag = 0) and (List.ChosenFolder = 2),
    'the closed folder around it is chosen');
  Model.CloseTagFolder(2, False);
  List.ChooseTag(2);
  Model.BeginChange;
  Model.RemoveTag(2);
  Model.EndChange;
  List.UpdateTags;
  Check((List.ItemIndex < 0) and (List.ChosenTag = 0), 'nothing is when it is gone');

  Modeler.LoadFromFile(ParamStr(1) + '/folders.ask');
  List.UpdateTags;
  Check((Names = 'G,F,B,A') and (Model.TagFolders[1].Folder = 2), 'from a file');
  List.Free;
end;

{ What the keys do that are held while painting }
procedure TestPaintKeys;
var
  Model: TSketchModel;
  Brick: TSketchMaterial;
  Map: TTextureMap;

  procedure Clicked(X, Y, Z: Double; Keys: TShiftState; Name: string);
  var
    Brush: TSketchMaterial;
  begin
    if Name <> '' then
    begin
      Brush := Default(TSketchMaterial);
      Brush.Name := Name;
      Brush.Color := Length(Name);
      Modeler.Editor.Brush := Brush;
    end;
    ClickAt(X, Y, Z, True, Keys);
  end;

  function CountWith(const Name: string): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to Model.NumFaces - 1 do
      if (Model.Faces[I].Paint.Front > 0) and
        (Model.Materials[Model.Faces[I].Paint.Front].Name = Name) then Inc(Result);
  end;

  function FaceUp(X: Double): Integer;
  var
    Ray: TRay3;
    Way: Double;
  begin
    Ray.Origin := Vector3(X, 500, 1e5);
    Ray.Direction := Vector3(0, 0, -1);
    Result := Model.FaceAt(Ray, Way);
  end;

begin
  Modeler.Clear;
  Model := Modeler.Model;
  Model.BeginChange;
  Model.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 1000, 0),
    Vector3(0, 1000, 0)], True, False);
  Model.DrawPath([Vector3(2000, 0, 0), Vector3(3000, 0, 0), Vector3(3000, 1000, 0),
    Vector3(2000, 1000, 0)], True, False);
  Model.EndChange;
  Model.BeginChange;
  Model.PushPull(1, 500);
  Model.PushPull(0, 500);
  Model.EndChange;
  Modeler.HomeView;
  Modeler.ZoomExtents;
  Modeler.Tool := stPaint;
  Clicked(500, 500, 500, [], 'a');
  Check(CountWith('a') = 1, 'one face');
  Clicked(2500, 500, 500, [ssAlt], 'bb');
  Check(CountWith('bb') = 6, 'all of a box that is connected and looks alike');
  Clicked(500, 0, 250, [ssAlt], 'ccc');
  Check((CountWith('ccc') = 5) and (CountWith('a') = 1), 'but not the painted one');
  Clicked(500, 500, 500, [ssShift], 'bb');
  Check((CountWith('a') = 0) and (CountWith('bb') = 7), 'the only one like it');
  Clicked(500, 500, 500, [ssShift, ssAlt], 'dddd');
  Check((CountWith('dddd') = 1) and (CountWith('bb') = 6), 'not those of the other box');
  Clicked(500, 500, 500, [ssShift], 'bb');
  Clicked(2500, 500, 500, [ssShift], 'eeeee');
  Check(CountWith('eeeee') = 7, 'also those of the other box');
  Clicked(500, 0, 250, [ssCommand], '');
  Check(Modeler.Editor.Brush.Name = 'ccc', 'taken from there');

  { A picture goes on from where it was taken. }
  Brick := Default(TSketchMaterial);
  Brick.Name := 'Brick';
  Brick.Width := 400;
  Brick.Height := 200;
  Brick.Image := TBytes.Create(1);
  Model.BeginChange;
  Model.AddMaterial(Brick);
  Model.PaintFace(FaceUp(500), Model.FindMaterial('Brick'), False);
  Model.PlaceTexture(FaceUp(500), False,
    TTextureMap.Create(1 / 400, 0, 0, 0.3, 0, 1 / 200, 0, 0.4, 0, 0, 0, 1));
  Model.EndChange;
  Clicked(500, 500, 500, [ssCommand], '');
  Clicked(2500, 500, 500, [], '');
  Check(Model.TextureOf(FaceUp(2500), False, Map), 'painted with it');
  CheckNear(0.3, Map[3], 1e-6, 'at the same place');
  Model.BeginChange;
  Model.SelectNone;
  Model.SelectFace(FaceUp(500), True);
  Model.EndChange;
  Check(not Modeler.Editor.TextureProjected, 'not projected yet');
  Check(Modeler.Editor.ProjectTexture(True) and Modeler.Editor.TextureProjected, 'now it is');
  Check(Modeler.Editor.ChangeTexture(tcReset), 'as at first');
  Check(not Modeler.Editor.TextureProjected and Model.TextureOf(FaceUp(500), False, Map),
    'and no more');
  CheckNear(0, Map[3], 1e-6, 'from the origin');
  { The choice of another one forgets the place. }
  Model.SelectNone;
  Clicked(2500, 500, 500, [ssCommand], '');
  Modeler.Editor.Brush := Modeler.Editor.Brush;
  Clicked(500, 500, 500, [], '');
  Check(Model.Faces[FaceUp(500)].Paint.FrontMap = nil, 'as it lies by itself');
  Modeler.Tool := stSelect;
end;

{ Copied things hang at the mouse until a click. }
procedure TestPasting;
var
  Model: TSketchModel;
  Editor: TSketchEditor;
  Undone: Integer;
  Paint: TSketchMaterial;
begin
  Paint := Default(TSketchMaterial);
  Paint.Name := 'Paint';
  Paint.Color := clRed;
  Modeler.Clear;
  Model := Modeler.Model;
  Editor := Modeler.Editor;
  Model.BeginChange;
  Model.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 1000, 0),
    Vector3(0, 1000, 0)], True, False);
  Model.DrawPath([Vector3(2000, 0, 0), Vector3(3000, 0, 0), Vector3(3000, 1000, 0),
    Vector3(2000, 1000, 0)], True, False);
  Model.EndChange;
  Modeler.HomeView;
  Modeler.ZoomExtents;
  Model.SelectNone;
  Model.SelectFace(0, True);
  Editor.MakePart(False, 'Plate');
  Editor.Copy;
  Check(Editor.CanPaste, 'copied');
  Editor.Paste;
  Check((Editor.Tool = stPlace) and (Model.NumPlaces = 1), 'at the mouse');
  Editor.Cancel;
  Check((Editor.Tool = stSelect) and not Model.Changing, 'given up');
  Editor.Paste;
  if CanDraw then SavePicture('pasting');
  ClickAt(2000, 1000, 0, True);
  Check((Model.NumPlaces = 2) and (Editor.Tool = stMove) and
    Model.Places[1].Selected, 'put down, and ready to be moved');
  CheckNear(2000, Model.Places[1].Place.Origin.X, 0.01, 'at the corner');
  CheckNear(1000, Model.Places[1].Place.Origin.Y, 0.01, 'of the other one');
  Editor.Paste(True);
  Check((Model.NumPlaces = 3) and Model.Places[2].Selected, 'in place');
  CheckNear(0, Model.Places[2].Place.Origin.X, 0.01, 'where it was');
  Editor.Cut;
  Check(Model.NumPlaces = 2, 'cut');
  Editor.Undo;
  Check(Model.NumPlaces = 3, 'in one step');
  { Into another model }
  Modeler.Clear;
  Editor.Paste(True);
  Check((Model.NumPlaces = 1) and (Model.Parts[0].Name = 'Plate'), 'in another model');
  Editor.LockSelected(True);
  Check(Editor.HasLocked, 'locked');
  if CanDraw then SavePicture('locked');
  Editor.EraseSelected;
  Check(Model.NumPlaces = 1, 'not erased');
  Model.SelectNone;
  Editor.Brush := Paint;
  Editor.Tool := stPaint;
  ClickAt(500, 500, 0);
  Check(Model.Places[0].Paint = 0, 'not painted');
  Model.SelectPlace(0, True);
  Editor.LockSelected(False);
  ClickAt(500, 500, 0);
  Check(Model.Places[0].Paint > 0, 'painted when it is free');
  Undone := Model.Changes;
  Editor.LockSelected(False);
  Check(Model.Changes = Undone, 'nothing to do');
  Editor.InvertSelection;
  Check(not Model.HasSelection, 'nothing else is there');
end;

{ The ways to look at a room, and to walk in it }
procedure TestCamera;
var
  Model: TSketchModel;
  Host: TWidgetHost;
  Before: TVector3;
  X, Y, Size: Double;
  I: Integer;

  procedure Drag(X1, Y1, X2, Y2: Integer; Shift: TShiftState = []);
  begin
    Host.MouseDown(mbLeft, [ssLeft] + Shift, X1, Y1);
    Host.MouseMove([ssLeft] + Shift, X2, Y2);
    Host.MouseUp(mbLeft, Shift, X2, Y2);
  end;

  { Holds the mouse there for some seconds. The timer of the view does not run here. }
  procedure Walk(X2, Y2: Integer; Seconds: Double; Shift: TShiftState = []);
  var
    K: Integer;
  begin
    Host.MouseDown(mbLeft, [ssLeft] + Shift, 400, 300);
    Host.MouseMove([ssLeft] + Shift, 400 + X2, 300 + Y2);
    for K := 1 to Round(Seconds * 50) do Modeler.WalkFor(1 / 50);
    Host.MouseUp(mbLeft, Shift, 400 + X2, 300 + Y2);
  end;

  procedure Stand(X, Y, Z: Double);
  begin
    Modeler.Camera.LookAt(Vector3(X, Y, Z), Vector3(X, Y + 1000, Z));
  end;

  procedure CheckPoint(const Expected, Actual: TVector3; const What: string);
  begin
    CheckNear(0, Length3(Sub3(Expected, Actual)), 1e-3, What);
  end;

  function FaceUnder(X, Y: Double): Integer;
  var
    Ray: TRay3;
    Way: Double;
  begin
    Ray.Origin := Vector3(X, Y, 1e5);
    Ray.Direction := Vector3(0, 0, -1);
    Result := Model.FaceAt(Ray, Way);
  end;

  procedure Block(X1, Y1, X2, Y2, Height: Double);
  begin
    Model.BeginChange;
    Model.DrawPolygon([Vector3(X1, Y1, 0), Vector3(X2, Y1, 0), Vector3(X2, Y2, 0),
      Vector3(X1, Y2, 0)]);
    Model.PushPull(FaceUnder((X1 + X2) / 2, (Y1 + Y2) / 2), Height);
    Model.EndChange;
  end;

begin
  Model := Modeler.Model;
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Modeler.Clear;
  Modeler.HomeView;
  Modeler.ForgetCameras;
  Modeler.ShowFigure := False;
  { Three steps, and a wall behind them }
  for I := 1 to 3 do Block(-2000, 2000 + I * 300, 2000, 2300 + I * 300, I * 180);
  Block(-2000, 6000, 2000, 6200, 2500);
  Modeler.ModelChanged;
  Modeler.Tool := stNone;

  Check(not Modeler.HasPreviousCamera and not Modeler.PreviousCamera, 'nothing before');
  Before := Modeler.Camera.Eye;
  Modeler.Navigation := snWindow;
  Check(Modeler.ToolHint <> '', 'it says what to do');
  Host.MouseDown(mbLeft, [ssLeft], 400, 250);
  Host.MouseMove([ssLeft], 600, 400);
  if CanDraw then SavePicture('window');
  CheckPoint(Before, Modeler.Camera.Eye, 'only a box so far');
  Before := Modeler.PickPoint(500, 325);
  Host.MouseUp(mbLeft, [], 600, 400);
  Modeler.Camera.Project(Before, X, Y);
  CheckNear(Modeler.ClientWidth / 2, X, 0.01, 'what was in the box is in the middle');
  CheckNear(Modeler.ClientHeight / 2, Y, 0.01, 'both ways');
  Size := Modeler.Camera.UnitsPerPixel(Before);
  Check(Modeler.PreviousCamera, 'back');
  CheckNear(Min(Modeler.ClientWidth / 200, Modeler.ClientHeight / 150),
    Modeler.Camera.UnitsPerPixel(Before) / Size, 0.01, 'the box fills the picture');
  Check(Modeler.HasNextCamera and Modeler.NextCamera and not Modeler.NextCamera, 'and forward');
  CheckNear(Size, Modeler.Camera.UnitsPerPixel(Before), 1e-6, 'to the same');
  Modeler.PreviousCamera;
  Modeler.Navigation := snOrbit;
  Drag(400, 300, 450, 300);
  Check(not Modeler.HasNextCamera and Modeler.HasPreviousCamera, 'another way goes on from here');
  Drag(400, 300, 450, 330, [ssAlt]);
  Check(not Modeler.Camera.Level, 'Option tilts the picture');
  Drag(400, 300, 410, 300);
  Check(Modeler.Camera.Level, 'until one turns without it');

  Before := Modeler.Camera.Eye;
  Modeler.SetStandardView(svTop);
  Modeler.PreviousCamera;
  CheckPoint(Before, Modeler.Camera.Eye, 'a view from above is one step');

  Modeler.Navigation := snZoom;
  Check(Modeler.MeasureName = '시야각', 'the angle can be typed');
  Enter('50deg');
  CheckNear(50, Modeler.FieldOfView, 1e-6, 'in degrees');
  Check(Modeler.Measure = '50°', 'which it shows');
  Enter('36mm');
  CheckNear(53.13, Modeler.FieldOfView, 0.01, 'or as a lens');
  Before := Modeler.Camera.Eye;
  Drag(400, 300, 400, 250, [ssShift]);
  Check(Modeler.FieldOfView < 50, 'or with the mouse');
  CheckPoint(Before, Modeler.Camera.Eye, 'which stays there');
  Modeler.FieldOfView := 35;

  { In front of the steps, with a look to the wall }
  Modeler.Camera.LookAt(Vector3(0, -6000, 6000), Vector3(0, 0, 0));
  Before := Modeler.PickPoint(400, 300);
  Modeler.Navigation := snStand;
  Drag(400, 300, 400, 300);
  CheckPoint(Vector3(Before.X, Before.Y, UsualEyeHeight), Modeler.Camera.Eye,
    'the eye is above the point');
  CheckNear(0, Modeler.Camera.Forward.Z, 1e-9, 'and looks ahead');
  Check(Modeler.Navigation = snLook, 'then one looks around');
  Enter('1500');
  CheckNear(1500, Modeler.Camera.Eye.Z, 1e-6, 'at another height');
  Before := Modeler.Camera.Eye;
  Drag(400, 300, 500, 300);
  CheckPoint(Before, Modeler.Camera.Eye, 'without moving');
  Check(Modeler.Camera.Forward.X > 0.1, 'to the right');
  Drag(400, 300, 400, 250);
  Check(Modeler.Camera.Forward.Z > 0.1, 'and up');
  Modeler.Camera.LookAt(Vector3(0, -6000, 6000), Vector3(0, 0, 0));
  Before := Modeler.PickPoint(400, 100);
  Modeler.Navigation := snStand;
  Drag(400, 300, 400, 100);
  Modeler.Camera.Project(Before, X, Y);
  CheckNear(Modeler.ClientWidth / 2, X, 0.01, 'it looks to where the mouse was let go');
  CheckNear(Modeler.ClientHeight / 2, Y, 0.01, 'both ways');
  Modeler.EyeHeight := UsualEyeHeight;

  Modeler.Navigation := snWalk;
  Stand(0, 0, 1600);
  Walk(0, -104, 1);
  CheckNear(100 * 0.008 * UsualEyeHeight, Modeler.Camera.Eye.Y, 1, 'one step after the other');
  CheckNear(1600, Modeler.Camera.Eye.Z, 1e-6, 'on the ground');
  Walk(0, -54, 2, [ssAlt]);
  CheckNear(400 * 0.008 * UsualEyeHeight, Modeler.Camera.Eye.Y, 1000, 'running is faster');
  Stand(0, 2450, 1600 + 180);
  Walk(0, -34, 0.8);
  CheckNear(1600 + 360, Modeler.Camera.Eye.Z, 1, 'up the stairs');
  Walk(0, 54, 2);
  CheckNear(1600, Modeler.Camera.Eye.Z, 1, 'and down again');
  Stand(0, 4000, 1600);
  Walk(0, -104, 6);
  Check((Modeler.Camera.Eye.Y < 6000) and (Modeler.Camera.Eye.Y > 5600), 'not through the wall');
  Walk(0, -104, 1, [ssCommand]);
  Check(Modeler.Camera.Eye.Y > 6200, 'or yes');
  Before := Modeler.Camera.Eye;
  Walk(50, -50, 1, [ssShift]);
  Check((Modeler.Camera.Eye.Z > Before.Z + 100) and (Modeler.Camera.Eye.X > Before.X + 100) and
    (Abs(Modeler.Camera.Eye.Y - Before.Y) < 1), 'up and to the side');
  Before := Modeler.Camera.Eye;
  Walk(104, 0, 1);
  CheckNear(Sin(DegToRad(20)), Modeler.Camera.Forward.X, 0.001, 'turns');
  CheckPoint(Before, Modeler.Camera.Eye, 'on the spot');
  Modeler.Navigation := snNone;
  Modeler.ShowFigure := True;
  Modeler.Clear;
  Modeler.HomeView;
end;

{ Drawing along other axes }
procedure TestAxes;
var
  Model: TSketchModel;
  Editor: TSketchEditor;
  Host: TWidgetHost;
  Place, Other: TPlace3;
  Ways: array[0..2] of TVector3;
  X, Y: Double;
  I: Integer;
  Name: string;

  procedure CheckWay(const Expected, Actual: TVector3; Tolerance: Double; const What: string);
  begin
    CheckNear(0, Length3(Sub3(Expected, Actual)), Tolerance, What);
  end;

  procedure Turn(Times: Integer);
  var
    J: Integer;
  begin
    for J := 1 to Times do
      (Modeler.Widget as THeadlessWidget).UserKey(vkMenu, []);
  end;

begin
  Model := Modeler.Model;
  Editor := Modeler.Editor;
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Modeler.Clear;
  Modeler.HomeView;
  Modeler.Camera.LookAt(Vector3(500, -3000, 5000), Vector3(500, 500, 0), Vector3(0, 0, 1));
  Modeler.Navigation := snNone;
  Modeler.Tool := stAxes;
  ClickAt(1000, 500, 0);
  ClickAt(1800, 1100, 0);
  Check(Editor.Measure = '', 'nothing to type');
  Modeler.Camera.Project(Vector3(400, 1300, 0), X, Y);
  Host.MouseMove([], Round(X), Round(Y));
  if CanDraw then SavePicture('axes');
  ClickAt(400, 1300, 0);
  Place := Model.Axes;
  CheckWay(Vector3(1000, 500, 0), Place.Origin, 6, 'the origin is at the first click');
  CheckWay(Vector3(0.8, 0.6, 0), Place.X, 0.01, 'red goes to the second');
  CheckWay(Vector3(-0.6, 0.8, 0), Place.Y, 0.01, 'green to the third');
  CheckWay(Vector3(0, 0, 1), Place.Z, 1e-6, 'and blue up');
  CheckWay(Place.Origin, Modeler.AxesPlace.Origin, 0, 'the view shows them');
  Check(Modeler.Tool = stSelect, 'and the tool is done');

  Modeler.Tool := stRectangle;
  ClickAt(1000, 500, 0);
  Host.MouseMove([], Round(X), Round(Y) - 40);
  Enter('800,500');
  Check(Model.NumFaces = 1, 'a rectangle');
  CheckNear(400000, Model.FaceArea(0), 1, 'of the size that was typed');
  Ways[0] := Normalize3(Sub3(Model.Points[1], Model.Points[0]));
  CheckNear(1, Max(Abs(Dot3(Ways[0], Place.X)), Abs(Dot3(Ways[0], Place.Y))), 1e-6,
    'which lies along the axes');
  Modeler.Tool := stPushPull;
  Model.BeginChange;
  Model.PushPull(0, 300);
  Model.EndChange;

  { The box of a group lies along them, too. }
  Model.SelectAll;
  Editor.MakePart(True, '');
  Check(Model.NumPlaces = 1, 'a group');
  CheckWay(Place.X, Model.Places[0].Place.X, 1e-6, 'with their directions');
  Check(Model.PartBox(0).Filled, 'and a box');
  CheckNear(500, Min(Model.PartBox(0).Max.X, Model.PartBox(0).Max.Y), 0.01, 'that is tight');
  CheckNear(0, Length3(Model.PartBox(0).Min), 0.01, 'from its corner');

  Modeler.Tool := stLine;
  ClickAt(-500, 0, 0);
  Check(Editor.KeyDown(vkRight, []), 'held to red');
  Modeler.Camera.Project(Vector3(500, 300, 0), X, Y);
  Host.MouseMove([], Round(X), Round(Y));
  Enter('1000');
  I := Model.NumEdges - 1;
  CheckWay(Place.X, Normalize3(Sub3(Model.Points[Model.Edges[I].B],
    Model.Points[Model.Edges[I].A])), 1e-6, 'a line along red');
  Editor.Cancel;

  Name := GetTempDir + 'axes-test.ask';
  Modeler.SaveToFile(Name);
  Modeler.Clear;
  Check(Model.Axes.X.X = 1, 'a new model has the usual ones');
  Modeler.LoadFromFile(Name);
  DeleteFile(Name);
  CheckWay(Place.X, Model.Axes.X, 1e-9, 'they are in the file');
  CheckWay(Place.Origin, Model.Axes.Origin, 1e-6, 'with their origin');

  Editor.ResetAxes;
  Check((Model.Axes.X.X = 1) and (Length3(Model.Axes.Origin) = 0), 'back to the usual ones');
  Editor.Undo;
  CheckWay(Place.X, Model.Axes.X, 1e-9, 'which can be undone');
  Editor.ResetAxes;
  Check(Model.OpenPart(0), 'inside of the group');
  Modeler.ModelChanged;
  Other := Model.Axes;
  CheckWay(Place.X, Other.X, 1e-6, 'there are its own');
  Editor.ResetAxes;
  CheckWay(Place.X, Model.Axes.X, 1e-6, 'which stay');
  Editor.ClosePart;
  Check(Model.Axes.X.X = 1, 'and outside the others');

  { Into a face: the roof of the group after it is exploded }
  Model.SelectNone;
  Model.SelectPlace(0, True);
  Editor.Explode;
  Model.SelectNone;
  Check(not Editor.AlignAxes, 'not without a face');
  for I := 0 to Model.NumFaces - 1 do
    if not Model.Faces[I].Dead and (Abs(Model.Faces[I].Normal.Z) < 0.1) then
    begin
      Model.SelectSurface(I, True);
      Check(Editor.AlignAxes, 'into a side');
      CheckNear(1, Abs(Dot3(Model.Faces[I].Normal, Model.Axes.Z)), 1e-6, 'blue looks out of it');
      Break;
    end;
  Editor.ResetAxes;

  { Option chooses which axis the mouse sets, first of all three and then of the two left. }
  Modeler.Tool := stAxes;
  ClickAt(1000, 500, 0);
  Turn(1);
  Check(Pos('녹색 축이', Modeler.ToolHint) > 0, 'green instead of red');
  ClickAt(1800, 1100, 0);
  Check(Pos('파란색 축이', Modeler.ToolHint) > 0, 'then blue, which is the next one');
  Turn(1);
  Check(Pos('빨간색 축이', Modeler.ToolHint) > 0, 'or red');
  ClickAt(1600, -300, 0);
  CheckWay(Vector3(0.8, 0.6, 0), Model.Axes.Y, 0.01, 'green goes to the second click');
  CheckWay(Vector3(0.6, -0.8, 0), Model.Axes.X, 0.01, 'red to the third');
  CheckWay(Vector3(0, 0, 1), Model.Axes.Z, 1e-6, 'and blue up');
  Editor.ResetAxes;
  Modeler.Tool := stAxes;
  ClickAt(1000, 500, 0);
  Turn(2);
  Check(Pos('파란색 축이', Modeler.ToolHint) > 0, 'blue after green');
  ClickAt(1800, 1100, 0);
  Check(Pos('빨간색 축이', Modeler.ToolHint) > 0, 'and red after blue');
  Turn(1);
  Check(Pos('녹색 축이', Modeler.ToolHint) > 0, 'the other one of the two');
  ClickAt(400, 1300, 0);
  CheckWay(Vector3(0.8, 0.6, 0), Model.Axes.Z, 0.01, 'blue goes to the second click');
  CheckWay(Vector3(-0.6, 0.8, 0), Model.Axes.Y, 0.01, 'green to the third');
  CheckWay(Cross3(Model.Axes.Y, Model.Axes.Z), Model.Axes.X, 1e-6, 'red as it must be');
  Editor.ResetAxes;
  Modeler.Tool := stAxes;
  ClickAt(1000, 500, 0);
  Turn(3);
  Check(Pos('빨간색 축이', Modeler.ToolHint) > 0, 'and red again');
  Modeler.Tool := stSelect;

  { The same numbers as in the window of SketchUp, one after the other }
  Editor.MoveAxes(Vector3(3000, 2000, 500), Vector3(0, 0, 30));
  Editor.MoveAxes(Vector3(2000, 0, 0), Vector3(30, 20, 40));
  CheckWay(Vector3(3000 + 2000 * Cos(Pi / 6), 3000, 500), Model.Axes.Origin, 1e-6,
    'along the axes before they turn');
  CheckWay(Vector3(0.279569, 0.955464, 0.094493), Model.Axes.X, 1e-5, 'red as in SketchUp');
  CheckWay(Vector3(-0.799844, 0.177326, 0.573415), Model.Axes.Y, 1e-5, 'and green');
  Editor.ResetAxes;

  { Two clicks at one place }
  Modeler.Tool := stAxes;
  ClickAt(-300, 300, 0);
  Turn(1);
  ClickAt(-300, 300, 0);
  CheckWay(Vector3(-300, 300, 0), Model.Axes.Origin, 6, 'only the origin goes there');
  Check(Model.Axes.X.X = 1, 'the directions stay');
  Modeler.Tool := stSelect;
  Modeler.Clear;
  Modeler.HomeView;
end;

{ Into a face: where the axes go in SketchUp for the same faces, seen from above or from below }
{ The edges of a polygon stay the ones of a polygon, with a number of their own, in a model that
  is put into another one. }
procedure TestPolygonNumbers;
var
  Model: TSketchModel;
  State: TSketchState;
  Part, I, Count: Integer;
  Fine: Boolean;

  procedure DrawOne;
  begin
    Modeler.Clear;
    Modeler.Camera.LookAt(Vector3(0, -10, 6000), Vector3(0, 0, 0));
    Modeler.Tool := stPolygon;
    ClickAt(500, 500, 0, True);
    ClickAt(900, 510, 0, True);
    Enter('400');
  end;

begin
  Model := Modeler.Model;
  DrawOne;
  State := Model.Whole;
  DrawOne;
  Model.BeginChange;
  Part := Model.AddModel('Hexagon', State);
  Model.EndChange;
  Count := Length(Model.Parts[Part].Content.Edges);
  Check(Count > 0, 'the polygon is there');
  Fine := True;
  for I := 0 to Count - 1 do
    if Model.Parts[Part].Content.Edges[I].Curve <> 2 * Model.Edges[0].Curve then Fine := False;
  Check(Model.Edges[0].Curve < 0, 'a polygon has a number below zero');
  Check(Fine, 'the added one has the next number below zero');
  Modeler.Clear;
end;

procedure TestAlign;
const
  Wide: array[0..3] of TVector3 = ((X: 7000; Y: 3000; Z: 0), (X: 11000; Y: 3000; Z: 0),
    (X: 11000; Y: 6000; Z: 0), (X: 7000; Y: 6000; Z: 0));
var
  Model: TSketchModel;

  procedure Try_(const Points: array of TVector3; const Origin, Red, Blue: TVector3;
    const What: string; Below: Boolean = False; Back: Boolean = False);
  var
    Away: Double;
  begin
    Modeler.Clear;
    Modeler.Projection := pkParallel;
    Away := 50000;
    if Below then Away := -Away;
    Modeler.Camera.LookAt(Vector3(10000, 5000, Away), Vector3(10000, 5000, 0), Vector3(0, 1, 0));
    Model.BeginChange;
    Model.DrawPolygon(Points);
    Model.SelectNone;
    Model.SelectSurface(Model.NumFaces - 1, True);
    { On the ground it looks down as it is drawn. }
    if (Model.Faces[Model.NumFaces - 1].Normal.Z < 0) <> Back then Model.ReverseSelected;
    Model.EndChange;
    Check(Modeler.Editor.AlignAxes, What);
    CheckNear(0, Length3(Sub3(Origin, Model.Axes.Origin)), 0.01, What + ': origin');
    CheckNear(0, Length3(Sub3(Normalize3(Red), Model.Axes.X)), 1e-4, What + ': red');
    CheckNear(0, Length3(Sub3(Normalize3(Blue), Model.Axes.Z)), 1e-4, What + ': blue');
  end;

begin
  Model := Modeler.Model;
  Try_(Wide, Wide[0], Vector3(1, 0, 0), Vector3(0, 0, 1), 'a rectangle');
  Try_(Wide, Wide[0], Vector3(1, 0, 0), Vector3(0, 0, 1), 'its back', False, True);
  Try_(Wide, Wide[1], Vector3(-1, 0, 0), Vector3(0, 0, -1), 'from below', True);
  Try_([Vector3(8000, 2000, 0), Vector3(11000, 2000, 0), Vector3(11000, 8000, 0),
    Vector3(8000, 8000, 0)], Vector3(8000, 2000, 0), Vector3(1, 0, 0), Vector3(0, 0, 1),
    'not along the longest side');
  Try_([Vector3(8000, 2000, 0), Vector3(12000, 4000, 0), Vector3(11000, 6000, 0),
    Vector3(7000, 4000, 0)], Vector3(8000, 2000, 0), Vector3(2, 1, 0), Vector3(0, 0, 1), 'turned');
  Try_([Vector3(9000, 2000, 0), Vector3(11000, 5464, 0), Vector3(9268, 6464, 0),
    Vector3(7268, 3000, 0)], Vector3(7268, 3000, 0), Vector3(1732, -1000, 0), Vector3(0, 0, 1),
    'turned far');
  Try_([Vector3(12000, 8000, 0), Vector3(6000, 6000, 0), Vector3(14000, 2000, 0)],
    Vector3(6000, 6000, 0), Vector3(3, 1, 0), Vector3(0, 0, 1), 'a triangle');
  Try_([Vector3(7000, 3000, 0), Vector3(11000, 3000, 0), Vector3(12000, 5000, 0),
    Vector3(9500, 6500, 0), Vector3(6500, 5500, 0)], Vector3(7000, 3000, 0), Vector3(1, 0, 0),
    Vector3(0, 0, 1), 'five sides');
  Try_([Vector3(9000, 4500, 0), Vector3(11000, 4500, 0), Vector3(11000, 7000, 0),
    Vector3(6000, 7000, 0), Vector3(6000, 3000, 0), Vector3(9000, 3000, 0)],
    Vector3(6000, 3000, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), 'with a notch');
  Try_([Vector3(7000, 3000, 2000), Vector3(11000, 3000, 2000), Vector3(11000, 6000, 0),
    Vector3(7000, 6000, 0)], Vector3(7000, 3000, 2000), Vector3(1, 0, 0), Vector3(0, 2, 3),
    'a slope');
  Try_([Vector3(8000, 2000, 500), Vector3(12000, 4000, 1500), Vector3(11000, 6000, 3500),
    Vector3(7000, 4000, 2500)], Vector3(8000, 2000, 500), Vector3(4, 2, 1),
    Vector3(0.14704, -0.66169, 0.73521), 'a steep one');
  Modeler.Clear;
  Modeler.Projection := pkPerspective;
  Modeler.HomeView;
end;

{ A line that goes along an axis ends just where it meets something, though the mouse is some
  pixels away from there. The places are those that SketchUp finds. }
procedure TestMeeting;
var
  Model: TSketchModel;
  Host: TWidgetHost;

  procedure Fresh;
  begin
    Modeler.Clear;
    Modeler.Projection := pkParallel;
    Modeler.Camera.LookAt(Vector3(10000, 5000, 50000), Vector3(10000, 5000, 0),
      Vector3(0, 1, 0));
    Modeler.Camera.Distance := 11000;
    Modeler.Tool := stLine;
  end;

  { Pixels from the place }
  procedure ClickNear(X, Y: Double; Right, Down: Integer);
  var
    PX, PY: Double;
  begin
    Check(Modeler.Camera.Project(Vector3(X, Y, 0), PX, PY), 'a place in the picture');
    Host.MouseMove([], Round(PX) + Right, Round(PY) + Down);
    Host.MouseDown(mbLeft, [ssLeft], Round(PX) + Right, Round(PY) + Down);
    Host.MouseUp(mbLeft, [], Round(PX) + Right, Round(PY) + Down);
  end;

  procedure Draw(const Corners: array of TVector3);
  begin
    Model.BeginChange;
    Model.DrawPolygon(Corners);
    Model.EndChange;
  end;

  { The line that was drawn last }
  procedure CheckLine(DX, Y, Tolerance: Double; const What: string);
  var
    A, B: TVector3;
    I: Integer;
  begin
    for I := Model.NumEdges - 1 downto 0 do
    begin
      A := Model.Points[Model.Edges[I].A];
      B := Model.Points[Model.Edges[I].B];
      if Model.Edges[I].Dead or (Abs(A.X - B.X) > 0.001) or (Min(A.X, B.X) < 7500) or
        (Max(A.X, B.X) > 10500) then Continue;
      CheckNear(Y, Max(A.Y, B.Y) - DX * A.X, Tolerance, What);
      Exit;
    end;
    Check(False, What + ': no line');
  end;

begin
  Model := Modeler.Model;
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Modeler.ShowFigure := False;

  Fresh;
  Draw([Vector3(7000, 3000, 0), Vector3(11000, 3000, 0), Vector3(11000, 6000, 0),
    Vector3(7000, 6000, 0)]);
  ClickNear(8000, 3000, 0, 0);
  ClickNear(8000, 6000, 3, -3);
  Check((Model.NumFaces = 2) and (Model.NumEdges = 7), 'across a face, without a rest');
  CheckLine(0, 6000, 0.001, 'up to the edge');

  Fresh;
  Draw([Vector3(7000, 3000, 0), Vector3(11000, 3000, 0), Vector3(11000, 7000, 0),
    Vector3(7000, 5000, 0)]);
  ClickNear(8000, 3000, 0, 0);
  ClickNear(8000, 5500, 2, -2);
  Check(Model.NumFaces = 2, 'across to a side that is aslant');
  CheckLine(0.5, 1500, 0.001, 'where both meet');

  Fresh;
  Draw([Vector3(7000, 3000, 0), Vector3(11000, 3000, 0), Vector3(11000, 6000, 0),
    Vector3(7000, 6000, 0)]);
  Model.SelectAll;
  Modeler.Editor.MakePart(True, '');
  Modeler.Tool := stLine;
  ClickNear(8000, 3000, 0, 0);
  ClickNear(8000, 6000, 3, -3);
  CheckLine(0, 6000, 0.001, 'up to the edge of a group');

  Fresh;
  Model.BeginChange;
  Model.AddGuide(NewGuide(Vector3(7000, 6000, 0), Vector3(8000, 6000, 0), True));
  Model.EndChange;
  ClickNear(9000, 4000, 0, 0);
  ClickNear(9000, 6000, 3, -3);
  CheckLine(0, 6000, 0.001, 'up to a guide');

  { Level with the first corner, though nothing is there }
  Fresh;
  ClickNear(7000, 3000, 0, 0);
  ClickNear(11000, 3000, 0, 0);
  ClickNear(11000, 6000, 0, 0);
  ClickNear(7000, 6000, 3, 2);
  Check(Model.NumEdges = 3, 'three lines');
  CheckNear(Model.Points[Model.Edges[0].A].X, Model.Points[Model.Edges[2].B].X, 0.001,
    'the last one ends above the first');
  ClickNear(7000, 3000, 0, 0);
  Check(Model.NumFaces = 1, 'a rectangle');

  Modeler.Tool := stSelect;
  Modeler.Clear;
  Modeler.Projection := pkPerspective;
  Modeler.HomeView;
end;

{ The same with the mouse as in SketchUp, one tool after the other }
procedure TestSteps;
{$I sketchup/steps.inc}
var
  Model: TSketchModel;
  Host: TWidgetHost;
  Words: TArray<string>;
  Dots: TFormatSettings;

  function Number(I: Integer): Double;
  begin
    Result := StrToFloat(Words[I], Dots);
  end;

  procedure Press(Twice: Boolean);
  var
    X, Y: Double;
  begin
    if Words[0] = 'px' then
    begin
      X := (Number(1) - 2) / 0.7875;
      Y := (Number(2) - 104.5) / 0.7875;
    end
    else
      Check(Modeler.Camera.Project(Vector3(Number(1), Number(2), Number(3)), X, Y), 'in front');
    Host.MouseMove([], Round(X), Round(Y));
    Host.MouseDown(mbLeft, [ssLeft], Round(X), Round(Y));
    Host.MouseUp(mbLeft, [], Round(X), Round(Y));
    if Twice then
    begin
      Host.MouseDown(mbLeft, [ssLeft, ssDouble], Round(X), Round(Y));
      Host.MouseUp(mbLeft, [], Round(X), Round(Y));
    end;
  end;

  procedure Measure(const Edges: TSketchEdges; const Faces: TSketchFaces;
    const Places: TSketchPlaces; const Points: TVectors; var Lines, Sides: Integer;
    var Long, Area: Double);
  var
    I, J, K: Integer;
    Sum: TVector3;
  begin
    for I := 0 to High(Edges) do
      if not Edges[I].Dead then
      begin
        Inc(Lines);
        Long := Long + Length3(Sub3(Points[Edges[I].B], Points[Edges[I].A]));
      end;
    for I := 0 to High(Faces) do
      if not Faces[I].Dead then
      begin
        Inc(Sides);
        Sum := Vector3(0, 0, 0);
        for J := 0 to High(Faces[I].Loops) do
          for K := 0 to High(Faces[I].Loops[J]) do
            Sum := Add3(Sum, Cross3(Points[Faces[I].Loops[J][K]],
              Points[Faces[I].Loops[J][(K + 1) mod Length(Faces[I].Loops[J])]]));
        Area := Area + Abs(Dot3(Sum, Faces[I].Normal)) / 2;
      end;
    for I := 0 to High(Places) do
      if not Places[I].Dead then
        with Model.Parts[Places[I].Part].Content do
          Measure(Edges, Faces, Places, Points, Lines, Sides, Long, Area);
  end;

  procedure CheckResult(const Name: string);
  var
    Lines, Sides: Integer;
    Long, Area: Double;
    State: TSketchState;
  begin
    Lines := 0;
    Sides := 0;
    Long := 0;
    Area := 0;
    State := Model.Whole;
    Measure(State.Edges, State.Faces, State.Places, State.Points, Lines, Sides, Long, Area);
    Check((Lines = StrToInt(Words[1])) and (Sides = StrToInt(Words[2])) and
      (Abs(Long - Number(3)) < 2) and (Abs(Area / 1000 - Number(4)) < 2),
      Format('%s: %d edges, %d faces, %.0f, %.0f', [Name, Lines, Sides, Long, Area / 1000]));
  end;

  procedure ChooseTool(const Name: string);
  var
    Tool: TSketchTool;
    Text: string;
  begin
    for Tool := Low(TSketchTool) to High(TSketchTool) do
    begin
      WriteStr(Text, Tool);
      if Text = Name then Modeler.Tool := Tool;
    end;
  end;

  procedure TakeStep(const Name: string);
  begin
    if Words[0] = 'tool' then ChooseTool(Words[1])
    else if (Words[0] = 'at') or (Words[0] = 'px') then Press(False)
    else if Words[0] = 'double' then Press(True)
    else if Words[0] = 'type' then Enter(Words[1])
    else if Words[0] = 'is' then CheckResult(Name)
    else if Words[0] = 'shift' then
    begin
      Model.BeginChange;
      Model.MoveSelected(Vector3(Number(1), Number(2), Number(3)));
      Model.EndChange;
      Model.SelectNone;
    end
    else if Words[1] = 'escape' then
      (Modeler.Widget as THeadlessWidget).UserKey(vkEscape, [])
    else if Words[1] = 'delete' then Modeler.Editor.EraseSelected
    else if Words[1] = 'all' then Model.SelectAll
    else if Words[1] = 'group' then Modeler.Editor.MakePart(True, '')
    else Check(False, 'an unknown step: ' + Words[0]);
  end;

var
  I, J: Integer;
  Parts: TArray<string>;
  Name: string;
  Before: TRect;
begin
  Model := Modeler.Model;
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Before := Modeler.BoundsRect;
  Modeler.SetBounds(0, 0, 1474, 844);
  Modeler.ShowFigure := False;
  for I := 0 to High(Steps) do
  begin
    J := Pos(': ', Steps[I]);
    Name := Copy(Steps[I], 1, J - 1);
    Modeler.Clear;
    Modeler.Tool := stSelect;
    Modeler.Camera.LookAt(Vector3(3600, -3400, 2900), Vector3(1000, 500, 250));
    Modeler.CameraChanged;
    Parts := Copy(Steps[I], J + 2, MaxInt).Split([';']);
    for J := 0 to High(Parts) do
    begin
      Words := Trim(Parts[J]).Split([' ']);
      TakeStep(Name);
    end;
  end;
  Modeler.BoundsRect := Before;
  Modeler.Tool := stSelect;
  Modeler.Clear;
  Modeler.HomeView;
end;

{ The tools that draw arcs, turned rectangles and lines by hand, and that turn things over }
procedure TestMoreTools;
var
  Model: TSketchModel;
  Editor: TSketchEditor;
  Host: TWidgetHost;
  I: Integer;
  Round_: TSketchRound;
  X, Y: Double;

  procedure Fresh;
  begin
    Modeler.Clear;
    Modeler.HomeView;
    Modeler.Camera.LookAt(Vector3(500, -4000, 5000), Vector3(500, 500, 0), Vector3(0, 0, 1));
  end;

  procedure MoveTo(const P: TVector3; Pressed: Boolean);
  begin
    Check(Modeler.Camera.Project(P, X, Y), 'in front');
    if Pressed then
      Host.MouseMove([ssLeft], Round(X), Round(Y))
    else
      Host.MouseMove([], Round(X), Round(Y));
  end;

  procedure Press(const P: TVector3);
  begin
    MoveTo(P, False);
    Host.MouseDown(mbLeft, [ssLeft], Round(X), Round(Y));
  end;

  procedure Leave;
  begin
    Host.MouseUp(mbLeft, [], Round(X), Round(Y));
    Sleep(500);
  end;

  function Area: Double;
  var
    J: Integer;
  begin
    Result := 0;
    for J := 0 to Model.NumFaces - 1 do
      Result := Result + Model.FaceArea(J);
  end;

begin
  Model := Modeler.Model;
  Editor := Modeler.Editor;
  Host := (Modeler.Widget as THeadlessWidget).Host;

  Fresh;
  Modeler.Tool := stCenterArc;
  ClickAt(0, 0, 0, True);
  ClickAt(1000, 0, 0, True);
  ClickAt(0, 800, 0, True);
  Check((Model.NumEdges = 12) and (Model.NumFaces = 0), 'a quarter in twelve parts');
  Check(Model.FindRound(0, Round_) and not Round_.Whole, 'it is an arc');
  CheckNear(1000, Round_.Radius, 6, 'with the radius of the second click');
  CheckNear(0, Model.Box.Min.X, 5, 'to the axis');
  Enter('180');
  CheckNear(-1000, Model.Box.Min.X, 5, 'typed afterwards');
  Enter('24s');
  Check(Model.NumEdges = 24, 'more parts');
  Enter('12s');

  { Selected edges are drawn again beside them. }
  Fresh;
  Model.BeginChange;
  Model.DrawPath([Vector3(0, 800, 0), Vector3(0, 0, 0), Vector3(1000, 0, 0)], False, False);
  Model.EndChange;
  Model.SelectAll;
  Modeler.Tool := stOffset;
  Check(Pos('골라 두었으면', Modeler.ToolHint) > 0, Modeler.ToolHint);
  ClickAt(500, 0, 0, True);
  MoveTo(Vector3(500, 200, 0), False);
  Check((Model.NumEdges = 4) and (Abs(Model.Box.Min.X) < 0.01), 'inside of the corner');
  MoveTo(Vector3(500, -200, 0), False);
  CheckNear(-200, Model.Box.Min.Y, 12, 'or outside');
  Enter('300');
  CheckNear(-300, Model.Box.Min.Y, 0.01, 'as far as typed');
  CheckNear(-300, Model.Box.Min.X, 0.01, 'on all of them');
  Enter('250');
  CheckNear(-250, Model.Box.Min.Y, 0.01, 'and corrected');
  Check(Model.NumEdges = 4, 'still one more line');

  { A selected face counts, wherever the first click is. }
  Fresh;
  Model.BeginChange;
  Model.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 800, 0),
    Vector3(0, 800, 0)], True, False);
  Model.EndChange;
  Model.SelectNone;
  Model.SelectFace(0, True);
  Modeler.Tool := stOffset;
  ClickAt(1500, 400, 0, True);
  Enter('100');
  Check(Model.NumFaces = 2, 'the selected face');
  { Beyond a corner the outline goes through the mouse. }
  Model.Undo;
  Model.SelectNone;
  Model.SelectFace(0, True);
  ClickAt(500, 0, 0, True);
  MoveTo(Vector3(1300, 1000, 0), False);
  CheckNear(1300, Model.Box.Max.X, 12, 'beside a corner');
  CheckNear(1100, Model.Box.Max.Y, 12, 'as far on both sides');
  Modeler.Editor.Cancel;

  Fresh;
  Modeler.Tool := stPie;
  ClickAt(0, 0, 0, True);
  MoveTo(Vector3(700, 0, 0), False);
  Enter('1000');
  MoveTo(Vector3(0, 700, 0), False);
  Enter('90');
  Check((Model.NumEdges = 14) and (Model.NumFaces = 1), 'a piece of a pie');
  CheckNear(12 / 2 * 1e6 * Sin(Pi / 24), Area, 500, 'its area');

  { It goes on beyond a half circle. }
  Fresh;
  ClickAt(0, 0, 0, True);
  ClickAt(1000, 0, 0, True);
  MoveTo(Vector3(0, 800, 0), False);
  MoveTo(Vector3(-800, 100, 0), False);
  MoveTo(Vector3(-800, -100, 0), False);
  ClickAt(0, -800, 0, True);
  Check(Model.NumEdges = 26, 'finer');
  CheckNear(24 / 2 * 1e6 * Sin(Pi * 1.5 / 24), Area, 30000, 'three quarters');

  Fresh;
  Modeler.Tool := stPointArc;
  ClickAt(1000, 0, 0, True);
  ClickAt(0, 1000, 0, True);
  ClickAt(-1000, 0, 0, True);
  Check(Model.NumEdges = 12, 'over three points');
  Check(Model.FindRound(0, Round_), 'an arc');
  CheckNear(1000, Round_.Radius, 15, 'its radius');

  Fresh;
  Modeler.Tool := stRotated;
  ClickAt(0, 0, 0, True);
  MoveTo(Vector3(600, 600, 0), False);
  Enter('1000');
  MoveTo(Vector3(1000, 400, 0), False);
  Enter('500');
  Check((Model.NumEdges = 4) and (Model.NumFaces = 1), 'a rectangle');
  CheckNear(500000, Area, 10, 'as typed');
  Fresh;
  ClickAt(0, 0, 0, True);
  ClickAt(1000, 0, 0, True);
  ClickAt(1000, 0, 400, True);
  Check(Model.NumFaces = 1, 'upright');
  CheckNear(1, Abs(Model.Faces[0].Normal.Y), 1e-6, 'really');

  Fresh;
  Modeler.Tool := stFreehand;
  Press(Vector3(0, 0, 0));
  for I := 1 to 20 do
    MoveTo(Vector3(I * 50, 200 * Sin(I * Pi / 10), 0), True);
  Leave;
  Check((Model.NumEdges > 10) and (Model.NumFaces = 0), 'a line by hand');
  Check(Model.Edges[0].Curve = Model.Edges[Model.NumEdges - 1].Curve, 'which is one');
  Fresh;
  Press(Vector3(0, 0, 0));
  for I := 1 to 40 do
    MoveTo(Vector3(500 - 500 * Cos(I * Pi / 20), 500 * Sin(I * Pi / 20), 0), True);
  Leave;
  Check(Model.NumFaces = 1, 'closed where it began');
  CheckNear(Pi * 250000, Area, 30000, 'nearly a circle');
  ClickAt(1500, 0, 0);
  Check((Model.NumFaces = 1) and not Model.Changing, 'a click draws nothing');

  { Turning over }
  Fresh;
  Model.BeginChange;
  Model.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(0, 500, 0)], True, False);
  Model.EndChange;
  Modeler.Tool := stMirror;
  ClickAt(300, 100, 0);
  Check(Model.HasSelection, 'takes what is there');
  if CanDraw then SavePicture('mirror');
  Editor.KeyDown(vkRight, []);
  Check(Model.NumEdges = 3, 'turned over');
  CheckNear(1000, Model.Points[2].X, 0.01, 'along the red axis');
  Check(Model.HasSelection, 'and still selected');
  Check(Model.Faces[0].Normal.Z > 0.9, Format('and looks up %g', [Model.Faces[0].Normal.Z]));
  Editor.KeyDown(vkRight, []);
  CheckNear(0, Model.Points[2].X, 0.01, 'and back');
  { The upright plane in the middle, by its upper end }
  ClickAt(500, 250, 150);
  Check(Abs(Model.Points[2].X - 1000) + Abs(Model.Points[2].Y) > 1, 'with a click');
  Editor.Undo;
  CheckNear(0, Model.Points[2].X, 0.01, 'taken back');
  Editor.KeyDown(vkMenu, []);
  Editor.KeyDown(vkLeft, []);
  Check(Model.NumFaces > 1, 'a copy');
  Editor.Undo;
  Editor.KeyDown(vkRight, []);
  Enter('500');
  CheckNear(2000, Model.Points[2].X, 0.01, 'at a plane that is 500 farther');

  { Around things }
  Fresh;
  Model.BeginChange;
  for I := 0 to 1 do
    Model.DrawPath([Vector3(I * 1000, 0, 0), Vector3(I * 1000 + 400, 0, 0),
      Vector3(I * 1000 + 400, 400, 0), Vector3(I * 1000, 400, 0)], True, False);
  Model.EndChange;
  Modeler.Tool := stLasso;
  { Against the clock, around the first one, and through the second one }
  Press(Vector3(-200, -200, 0));
  MoveTo(Vector3(1200, -200, 0), True);
  MoveTo(Vector3(1200, 600, 0), True);
  MoveTo(Vector3(-200, 600, 0), True);
  if CanDraw then SavePicture('lasso');
  Leave;
  Check(Model.Faces[0].Selected and not Model.Faces[1].Selected, 'only what is all inside');
  Press(Vector3(-200, -200, 0));
  MoveTo(Vector3(-200, 600, 0), True);
  MoveTo(Vector3(1200, 600, 0), True);
  MoveTo(Vector3(1200, -200, 0), True);
  Leave;
  Check(Model.Faces[0].Selected and Model.Faces[1].Selected, 'also what is touched');
  Modeler.Tool := stSelect;
end;

type
  { Counts pictures, and ends a film after some of them }
  TFilmWatcher = class
    Seen, Total, Last: Integer;
    procedure Progress(Sender: TObject; Done, All: Integer; var Goes: Boolean);
  end;

procedure TFilmWatcher.Progress(Sender: TObject; Done, All: Integer; var Goes: Boolean);
begin
  Seen := Done;
  Total := All;
  if Done = Last then Goes := False;
end;

{ Two scenes: a box from the front, and in another color from the right }
procedure TestFilm;
var
  Film: TSketchFilm;
  Watcher: TFilmWatcher;
  Model: TSketchModel;
  Style: TSketchStyle;
  Tour: TTourStyle;
  Eye: TVector3;
  Path: string;
  Bitmap: TBitmap;
  Revision: Integer;
  Data: TBytes;
begin
  Modeler.Clear;
  Model := Modeler.Model;
  Film := TSketchFilm.Create(Form);
  Watcher := TFilmWatcher.Create;
  Bitmap := TBitmap.Create;
  Path := ParamStr(1) + '/film.avi';
  try
    Check((Film.Duration = 0) and (Film.PictureCount = 0), 'nothing without a model');
    Film.Modeler := Modeler;
    Film.OnProgress := Watcher.Progress;
    try
      Film.SaveToFile(Path);
      Check(False, 'a film without scenes');
    except
      on ESketchError do Check(True, '');
    end;
    Model.BeginChange;
    Model.DrawPath([Vector3(0, 0, 0), Vector3(2000, 0, 0), Vector3(2000, 1000, 0),
      Vector3(0, 1000, 0)], True, False);
    Model.PushPull(0, 1500 * Model.Faces[0].Normal.Z);
    Modeler.Camera.LookAt(Vector3(1000, -6000, 1500), Vector3(1000, 500, 700));
    Model.AddScene(1, Model.TakeScene('A', TakeCamera(Modeler.Camera)));
    Style := Model.Style;
    Style.Sky := False;
    Style.GroundColor := clBlack;
    Model.Style := Style;
    Modeler.Camera.LookAt(Vector3(7000, 500, 1500), Vector3(1000, 500, 700));
    Model.AddScene(2, Model.TakeScene('B', TakeCamera(Modeler.Camera)));
    Model.EndChange;
    Tour := Model.Tour;
    Tour.MoveTime := 1;
    Tour.StayTime := 0.5;
    Model.Tour := Tour;
    Model.SelectAll;
    Modeler.Camera.LookAt(Vector3(-3000, -4000, 3000), Vector3(0, 0, 0));
    Eye := Modeler.Camera.Eye;
    Revision := Model.Revision;

    Film.PixelWidth := 320;
    Film.PixelHeight := 180;
    Film.Rate := 10;
    CheckNear(3, Film.Duration, 1e-9, 'there and back');
    Film.LoopsBack := False;
    CheckNear(2, Film.Duration, 1e-9, 'only there');
    Check(Film.PictureCount = 20, 'pictures');
    if not CanDraw then Exit;
    DeleteFile(Path);
    Check(Film.SaveToFile(Path) and FileExists(Path), 'a film');
    Check((Watcher.Seen = 20) and (Watcher.Total = 20), 'somebody sees how far it is');
    Data := ReadFile(Path);
    Check((Length(Data) > 20000) and (Data[0] = Ord('R')) and (PLongWord(@Data[4])^ =
      LongWord(Length(Data)) - 8), 'a file that says how long it is');
    CheckNear(0, Length3(Sub3(Eye, Modeler.Camera.Eye)), 1e-6, 'the camera is back');
    Check((Model.Revision = Revision) and Model.HasSelection and not Model.Style.Sky,
      'the model has not changed');

    { The user changes the mind. }
    Watcher.Last := 5;
    Check(not Film.SaveToFile(Path) and (Watcher.Seen = 5), 'ended');
    Check(Length(ReadFile(Path)) = Length(Data), 'the old one is still there');
    Check(not FileExists(ParamStr(1) + '/film.part.avi'), 'and nothing else');
    Path := ParamStr(1) + '/filmed.png';
    Check(not Film.SaveToFile(Path) and not FileExists(NumberedName(Path, 1)), 'no pictures');
    Watcher.Last := 0;
    Film.Rate := 2;
    Check(Film.SaveToFile(Path) and FileExists(NumberedName(Path, 4)) and
      not FileExists(NumberedName(Path, 5)), 'four pictures');
    try
      Film.SaveToFile(ParamStr(1) + '/film.doc');
      Check(False, 'an unknown film');
    except
      on ESketchError do Check(True, '');
    end;

    { What one sees }
    Film.TakePicture(Bitmap, 0);
    Check((Bitmap.Width = 320) and (Bitmap.Canvas.Pixels[5, 175] <> clBlack), 'the first');
    Film.TakePicture(Bitmap, 1.9);
    Check(Bitmap.Canvas.Pixels[5, 175] = clBlack, 'the second');
    Check(Film.TakePreview(Bitmap, 1.9, 200, 90) and (Bitmap.Width = 160) and
      (Bitmap.Height = 90) and (Bitmap.Canvas.Pixels[2, 87] = clBlack), 'a small one');
    Film.LineScale := 4;
    Film.TakePicture(Bitmap, 0);
    WritePicture(Bitmap, ParamStr(1) + '/film-thick.png');
  finally
    Bitmap.Free;
    Watcher.Free;
    Film.Free;
  end;
end;

procedure TestTour;
var
  Tour: TSketchTour;
  Model: TSketchModel;
  Watcher: TWatcher;
  Times: TSceneTour;
  Style: TTourStyle;
  I: Integer;

  function EyeX: Double;
  begin
    Result := Modeler.Camera.Eye.X;
  end;

begin
  Modeler.Clear;
  Model := Modeler.Model;
  Watcher := TWatcher.Create;
  Tour := TSketchTour.Create(Form);
  try
    Tour.Play;
    Tour.ShowScene(1);
    Tour.ShowAt(1);
    Check((Tour.State = tsStill) and (Tour.Duration = 0), 'nothing without a model');
    Tour.Modeler := Modeler;
    Tour.OnChange := Watcher.Changed;
    Tour.Play;
    Check((Tour.State = tsStill) and (Tour.Duration = 0), 'nothing without scenes');
    Model.BeginChange;
    for I := 1 to 4 do
    begin
      { They look the same way, so that the camera goes straight. }
      Modeler.Camera.LookAt(Vector3(I * 1000, -5000, 1000), Vector3(I * 1000, 0, 0));
      Model.AddScene(I, Model.TakeScene('S', TakeCamera(Modeler.Camera)));
    end;
    Times := Default(TSceneTour);
    Times.Skipped := True;
    Model.SetSceneTour(3, Times);
    Times := Default(TSceneTour);
    Times.OwnMove := True;
    Times.MoveTime := 4;
    Times.OwnStay := True;
    Times.StayTime := 0.5;
    Model.SetSceneTour(4, Times);
    Model.EndChange;
    { Its times stay when it gets another picture. }
    Model.BeginChange;
    Model.SetSceneParts(4, [Low(TScenePart)..High(TScenePart)] - [spStyle],
      TakeCamera(Modeler.Camera));
    Model.UpdateScene(4, TakeCamera(Modeler.Camera));
    Model.EndChange;
    Check(Model.Scenes[4].Tour.OwnMove and (Model.Scenes[4].Name = 'S') and
      not (spStyle in Model.SceneParts(4)), 'updated');
    CheckNear(1 + 2 + 1 + 4 + 0.5, Tour.Duration, 1e-9, 'how long it is');

    { To one scene, slowly at the ends }
    Tour.ShowScene(1, False);
    Check((Tour.State = tsStill) and (Tour.Current = 1) and (Watcher.Changes = 1), 'there');
    CheckNear(1000, EyeX, 1e-6, 'its camera');
    Tour.ShowScene(2);
    Check((Tour.State = tsMoving) and (Tour.Current = 2), 'on the way');
    Tour.Advance(0.5);
    CheckNear(1156.25, EyeX, 1e-6, 'after a quarter of the time');
    Tour.Advance(1.5);
    Check(Tour.State = tsStill, 'it is there');
    CheckNear(2000, EyeX, 1e-6, 'at the end of the way');
    Tour.ShowScene(1);
    Tour.Advance(1);
    Tour.Finish;
    CheckNear(1000, EyeX, 1e-6, 'at once');
    Tour.ShowScene(2);
    Tour.Advance(1);
    Tour.Stop;
    CheckNear(1500, EyeX, 1e-6, 'or it stays on the way');

    { All of them, evenly }
    Tour.ShowScene(1, False);
    Tour.Play;
    Check((Tour.State = tsPlaying) and (Tour.Current = 2), 'to the next one');
    Tour.Advance(0.5);
    CheckNear(1250, EyeX, 1e-6, 'evenly');
    Tour.Pause;
    Tour.Advance(1);
    Check(Tour.State = tsPaused, 'it waits');
    CheckNear(1250, EyeX, 1e-6, 'where it is');
    Tour.Play;
    Tour.Advance(1.5);
    Check((Tour.State = tsPlaying) and (Tour.Current = 2), 'arrived');
    CheckNear(2000, EyeX, 1e-6, 'at the second one');
    Tour.Advance(0.9);
    Check(Tour.Current = 2, 'it stays for a second');
    Tour.Advance(1.1);
    Check(Tour.Current = 4, 'without the third one');
    CheckNear(2500, EyeX, 1e-6, 'in its own time');
    Tour.Advance(3);
    Tour.Advance(0.5);
    Check((Tour.State = tsPlaying) and (Tour.Current = 1), 'from the beginning again');
    Style := Model.Tour;
    Style.Loops := False;
    Model.Tour := Style;
    Tour.ShowScene(4, False);
    Tour.Play;
    Check((Tour.State = tsPlaying) and (Tour.Current = 1), 'it starts again');
    for I := 1 to 20 do
      Tour.Advance(1);
    Check((Tour.State = tsStill) and (Tour.Current = 4), 'and ends at the last one');

    { Without any time every scene is there for a moment. }
    Style.Loops := True;
    Style.Moves := False;
    Style.StayTime := 0;
    Model.Tour := Style;
    Tour.Play;
    Tour.Advance(5);
    Check(Tour.Current = 1, 'the first');
    Tour.Advance(5);
    Tour.Advance(5);
    Check(Tour.Current = 2, 'the second');
    Tour.Stop;
    Tour.ShowScene(1);
    Check(Tour.State = tsStill, 'no way');
    CheckNear(1000, EyeX, 1e-6, 'but there');

    { What the user does ends it. }
    Model.Tour := DefaultTour;
    Tour.Play;
    Tour.Advance(0.5);
    Modeler.Camera.LookAt(Vector3(0, -5000, 1000), Vector3(0, 0, 0));
    Tour.Advance(0.1);
    Check(Tour.State = tsStill, 'the user moved');
    CheckNear(0, EyeX, 1e-6, 'and stays there');

    { At a time }
    Tour.ShowAt(0.5);
    CheckNear(1000, EyeX, 1e-6, 'first');
    Tour.ShowAt(2);
    CheckNear(1500, EyeX, 1e-6, 'between them');
    Check(Tour.Current = 2, 'with what belongs to the second');
    Tour.ShowAt(6);
    CheckNear(3000, EyeX, 1e-6, 'later');
    Tour.ShowAt(100);
    CheckNear(4000, EyeX, 1e-6, 'the end');
    CheckNear(1 + 2 + 1 + 4 + 0.5 + 2, Tour.Duration(True), 1e-9, 'and back');
    Tour.ShowAt(9.5, True);
    CheckNear(2500, EyeX, 1e-6, 'on the way back');
    Check(Tour.Current = 1, 'to the first one');
    Tour.ShowAt(100, True);
    CheckNear(1000, EyeX, 1e-6, 'at the first one again');
    Tour.ShowAt(100);

    { The settings are in the file, and Undo leaves them. }
    Style := DefaultTour;
    Style.MoveTime := 3.5;
    Style.Loops := False;
    Model.Tour := Style;
    Model.BeginChange;
    Model.RemoveScene(4);
    Model.EndChange;
    Check(Tour.Current = 0, 'its scene is gone');
    Modeler.Editor.Undo;
    Check((Model.Tour.MoveTime = 3.5) and not Model.Tour.Loops, 'not an undo step');
    Modeler.SaveToFile(ParamStr(1) + '/tour.ask');
    Modeler.Clear;
    Check(Model.Tour.MoveTime = 2, 'as usual again');
    Modeler.LoadFromFile(ParamStr(1) + '/tour.ask');
    Check((Model.Tour.MoveTime = 3.5) and not Model.Tour.Loops and Model.Tour.Moves,
      'the file has it');
    Check(Model.Scenes[3].Tour.Skipped and not Model.Scenes[1].Tour.Skipped, 'left out');
    with Model.Scenes[4].Tour do
      Check(OwnMove and (MoveTime = 4) and OwnStay and (StayTime = 0.5), 'its own times');
  finally
    Tour.Free;
    Watcher.Free;
  end;
  Modeler.Clear;
  Modeler.HomeView;
end;

{ Squares beside each other: two places of one component, a group, and one alone. The group
  also has a place of the component, behind its own square. }
procedure FourSquares;
var
  Model: TSketchModel;
  I: Integer;

  procedure Draw(X, Y, Z: Double);
  begin
    Model.DrawPath([Vector3(X, Y, Z), Vector3(X + 400, Y, Z), Vector3(X + 400, Y + 400, Z),
      Vector3(X, Y + 400, Z)], True, False);
  end;

begin
  Modeler.Clear;
  Modeler.ShowFigure := False;
  Model := Modeler.Model;
  Model.BeginChange;
  Model.AddTag('A');
  Model.AddTag('B');
  Draw(0, 0, 0);
  Model.SelectAll;
  Model.MakePart(False, 'Square');
  Model.CopySelected(Vector3(600, 0, 0));
  Model.CopySelected(Vector3(600, 600, 0));
  Draw(1200, 0, 0);
  for I := 0 to Model.NumFaces - 1 do
    if not Model.Faces[I].Dead then Model.SelectFace(I, True);
  Model.SelectConnected;
  Model.MakePart(True, 'Group');
  Model.SelectNone;
  Draw(1800, 0, 0);
  Model.EndChange;
  Modeler.Camera.LookAt(Vector3(1100, -300, 4000), Vector3(1100, 300, 0));
  Modeler.ZoomExtents;
end;

procedure TestTagTool;
var
  Model: TSketchModel;
  List: TSketchTagList;
  I, Tagged: Integer;

  function Tags: string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to Model.NumPlaces - 1 do
      Result := Result + IntToStr(Model.Places[I].Tag);
    Result := Result + ' ' + IntToStr(Model.Faces[0].Paint.Tag);
  end;

  { The tag of the place in the group }
  function Inside: Integer;
  var
    I: Integer;
  begin
    Result := -1;
    for I := 0 to Model.NumParts - 1 do
      if Model.Parts[I].Content.Places <> nil then
        Result := Model.Parts[I].Content.Places[0].Tag;
  end;

  procedure Point(X, Y: Double);
  var
    PX, PY: Double;
  begin
    Modeler.Camera.Project(Vector3(X, Y, 0), PX, PY);
    (Modeler.Widget as THeadlessWidget).Host.MouseMove([], Round(PX), Round(PY));
  end;

begin
  FourSquares;
  Model := Modeler.Model;
  List := TSketchTagList.Create(Form);
  try
    List.Parent := Form;
    List.Modeler := Modeler;
    Modeler.Tool := stTag;
    Check(Pos('뗄', Modeler.ToolHint) > 0, 'without a tag it takes tags away');
    List.ChooseTag(2);
    Check(Modeler.Editor.Tag = 2, 'the list chooses');
    Check(Pos('"B"', Modeler.ToolHint) > 0, 'and the hint says so: ' + Modeler.ToolHint);
    Tagged := -1;
    ClickAt(200, 200, 0);
    for I := 0 to Model.NumPlaces - 1 do
      if Model.Places[I].Tag = 2 then Tagged := I;
    Check((Tagged >= 0) and (Pos('0', Tags) > 0) and not Model.HasSelection,
      'one place: ' + Tags);
    Check(Pos('지금 태그: B', Modeler.ToolHint) = 1, 'it says what is there');
    Point(2000, 200);
    Check(Pos('지금 태그: 없음', Modeler.ToolHint) = 1, 'nothing there');
    Point(2000, 1500);
    Check(Pos('지금', Modeler.ToolHint) = 0, 'nothing at all');
    Modeler.Editor.Undo;
    Check(Tags = '000 0', 'in one step');
    ClickAt(200, 200, 0, False, [ssAlt]);
    I := Tagged;
    Check((Model.Places[I].Tag = 2) and (Length(StringReplace(Tags, '2', '',
      [rfReplaceAll])) = 3), 'all places of a component: ' + Tags);
    Check(Inside = 2, 'also that in the group');
    List.ChooseTag(1);
    ClickAt(2000, 200, 0);
    Check(Model.Faces[0].Paint.Tag = 1, 'a face');
    ClickAt(2000, 0, 0);
    Tagged := 0;
    for I := 0 to Model.NumEdges - 1 do
      if Model.Edges[I].Tag = 1 then Inc(Tagged);
    Check(Tagged = 1, 'an edge');
    { From the drawing to the list }
    ClickAt(200, 200, 0, False, [ssCommand]);
    Check(Modeler.Editor.Tag = 2, 'taken from there');
    List.UpdateTags;
    Check(List.ChosenTag = 2, 'the list shows it');
    ClickAt(2000, 200, 0, False, [ssShift]);
    Check((Model.Faces[0].Paint.Tag = 2) and (Pos('1', Tags) = 0), 'all with the same one');
    Tagged := 0;
    for I := 0 to Model.NumEdges - 1 do
      if Model.Edges[I].Tag = 1 then Inc(Tagged);
    Check(Tagged = 0, 'also the edge');
    Modeler.Editor.Tag := 0;
    List.UpdateTags;
    Check(List.ChosenTag = 0, 'none in the list');
    ClickAt(2000, 200, 0, False, [ssShift]);
    Check(Tags = '000 0', 'all without one: ' + Tags);
    Modeler.Editor.Tag := 1;
    ClickAt(2000, 200, 0, False, [ssShift]);
    Check(Tags = '111 1', 'everything has one: ' + Tags);
    Modeler.Clear;
    Check(Modeler.Editor.Tag = 0, 'gone with the model');
  finally
    List.Free;
  end;
  Modeler.Tool := stSelect;
end;

{ What is around an open part }
procedure TestHiding;
var
  Model: TSketchModel;
  Style: TSketchStyle;
  I: Integer;
  Own, Alike, Inside, Group, Alone, Around: Integer;

  procedure Look(const Name: string);
  var
    Bitmap: TBitmap;

    function Light(X, Y: Double): Integer;
    var
      PX, PY: Double;
    begin
      Modeler.Camera.Project(Vector3(X, Y, 0), PX, PY);
      Result := ColorToRGB(Bitmap.Canvas.Pixels[Round(PX), Round(PY)]) and $FF;
    end;

  begin
    Bitmap := TBitmap.Create;
    try
      Modeler.CopyTo(Bitmap);
      Bitmap.SaveToFile(ParamStr(1) + '/hiding-' + Name + '.bmp');
      Own := Light(200, 200);
      Alike := Light(800, 200);
      Inside := Light(1400, 800);
      Group := Light(1400, 200);
      Alone := Light(2000, 200);
      Around := Light(200, 800);
    finally
      Bitmap.Free;
    end;
  end;

  { The corner of a square, so far to the right }
  function Finds(X: Double): Boolean;
  var
    PX, PY: Double;
  begin
    Modeler.Camera.Project(Vector3(X, 0, 0), PX, PY);
    (Modeler.Widget as THeadlessWidget).Host.MouseMove([], 5, 5);
    (Modeler.Widget as THeadlessWidget).Host.MouseMove([], Round(PX), Round(PY));
    Result := Pos('끝점', Modeler.ToolHint) = 1;
  end;

begin
  if not CanDraw then Exit;
  FourSquares;
  Model := Modeler.Model;
  Style := Model.Style;
  Style.Sky := False;
  Style.Ground := False;
  Style.Axes := False;
  Style.BackColor := $404040;
  Style.FrontColor := $808080;
  Style.SkyColor := $00FF00;
  Modeler.Editor.SetStyle(Style);
  Look('closed');
  Check((Own = Alike) and (Own = Group) and (Own = Alone) and (Own <> Around), 'all the same');
  for I := 0 to Model.NumPlaces - 1 do
    if (Model.NumOpen = 0) and (PlacePoint(Model.Places[I].Place,
      Vector3(0, 0, 0)).X < 100) then Model.OpenPart(I);
  Check(Model.NumOpen = 1, 'one is open');
  Look('open');
  Check((Alike > Own + 20) and (Group > Alike + 20) and (Group = Alone) and
    (Inside = Alike), Format(
    'the others are paler: %d %d %d %d', [Own, Alike, Group, Alone]));
  Style.HideRest := True;
  Modeler.Editor.SetStyle(Style);
  Look('rest');
  Check((Alike > Own + 20) and (Alike <> Around) and (Inside = Alike) and (Group = Around) and (Alone = Around),
    'only those of the same component');
  Style.HideAlike := True;
  Modeler.Editor.SetStyle(Style);
  Look('both');
  Check((Own <> Around) and (Alike = Around) and (Group = Around), 'only the open one');
  Style.HideRest := False;
  Modeler.Editor.SetStyle(Style);
  Look('alike');
  Check((Alike = Around) and (Inside = Around) and (Group <> Around) and (Alone <> Around),
    'or without these');
  Style.RestColor := 1;
  Modeler.Editor.SetStyle(Style);
  Look('strong');
  Check(Group = Own, 'as strong as the open one');
  { The mouse only finds the corners that are there. }
  Modeler.Tool := stLine;
  Check(Finds(1600) and not Finds(1000), 'those of the group');
  Style.HideAlike := False;
  Style.HideRest := True;
  Modeler.Editor.SetStyle(Style);
  Check(not Finds(1600) and Finds(1000), 'those of the other place');
  Style.HideAlike := True;
  Style.HideRest := False;
  Modeler.Editor.SetStyle(Style);
  Modeler.SaveToFile(ParamStr(1) + '/hiding.ask');
  Modeler.LoadFromFile(ParamStr(1) + '/hiding.ask');
  Check(Model.Style.HideAlike and not Model.Style.HideRest and (Model.Style.RestColor = 1) and
    (Model.Style.AlikeColor = 0.5), 'the file has it');
  Modeler.Tool := stSelect;
  Modeler.Clear;
  Modeler.ShowFigure := True;
end;

procedure TestPhotoMatch;
const
  Ratio = 4 / 3;
var
  Match: TSketchPhotoMatch;
  Model: TSketchModel;
  Taken, Other: TSketchCamera;
  View: TMatchView;
  Bars, Bad: TMatchBars;
  Photo: TBytes;
  Bitmap: TBitmap;
  Png: TPngImage;
  Stream: TBytesStream;
  Host: TWidgetHost;
  Watcher: TWatcher;
  Eye: TVector3;
  I, Painted, Whole: Integer;
  Height: Double;
  Map: TTextureMap;
  FileName: string;

  { Where a point is in the photo }
  function Seen(X, Y, Z: Double): TMatchPoint;
  var
    Map: TArray<Double>;

    function Row(Index: Integer): Double;
    begin
      Result := Map[Index * 4] * X + Map[Index * 4 + 1] * Y + Map[Index * 4 + 2] * Z +
        Map[Index * 4 + 3];
    end;

  begin
    Map := PhotoMap(Taken);
    Result := MatchPoint(Row(0) / Row(2) * Ratio, Row(1) / Row(2));
  end;

  procedure Lay(Bar: Integer; const A, B: TMatchPoint);
  begin
    Bars[Bar][0] := A;
    Bars[Bar][1] := B;
  end;

  { Pulls something from one place of the photo to another }
  procedure Pull(const A, B: TMatchPoint; Button: TMouseButton = mbLeft);
  var
    Left, Top, Right, Bottom, High: Double;
    X1, Y1, X2, Y2: Integer;
    Keys: TShiftState;
  begin
    Modeler.Camera.SetViewSize(Modeler.ClientWidth, Modeler.ClientHeight);
    Modeler.Camera.GetFrame(Left, Top, Right, Bottom);
    High := Bottom - Top;
    X1 := Round(Left + A.X * High);
    Y1 := Round(Bottom - A.Y * High);
    X2 := Round(Left + B.X * High);
    Y2 := Round(Bottom - B.Y * High);
    Keys := [ssLeft];
    if Button = mbMiddle then Keys := [ssMiddle];
    Host.MouseMove([], X1, Y1);
    Host.MouseDown(Button, Keys, X1, Y1);
    Host.MouseMove(Keys, (X1 + X2) div 2, (Y1 + Y2) div 2);
    Host.MouseMove(Keys, X2, Y2);
    Host.MouseUp(Button, [], X2, Y2);
    Sleep(500);
  end;

  function PaintedFaces: Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to Model.NumFaces - 1 do
      Inc(Result, Ord(Model.Faces[I].Paint.Front + Model.Faces[I].Paint.Back > 0));
  end;

  { How large all painted faces are }
  function PaintedArea: Double;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to Model.NumFaces - 1 do
      if Model.Faces[I].Paint.Front + Model.Faces[I].Paint.Back > 0 then
        Result := Result + Model.FaceArea(I);
  end;

begin
  Taken := Default(TSketchCamera);
  Taken.Known := True;
  Taken.Eye := Vector3(-4500, -6000, 2600);
  Taken.Target := Vector3(600, 500, 700);
  Taken.FieldOfView := RadToDeg(2 * ArcTan(0.4));
  Taken.Ratio := Ratio;
  { There and back }
  View := ViewOf(Taken, NoPlace3, Ratio);
  CheckNear(1.25, View.Focal, 1e-9, 'the focal length');
  Other := CameraOf(View, NoPlace3);
  CheckNear(0, Length3(Sub3(Other.Eye, Taken.Eye)), 1e-6, 'the same eye');
  CheckNear(0, Length3(Cross3(Normalize3(Sub3(Other.Target, Other.Eye)),
    Normalize3(Sub3(Taken.Target, Taken.Eye)))), 1e-9, 'the same way');
  Check(BarsFit(View, BarsOf(View)), 'bars that fit');
  { The edges of a box }
  Lay(0, Seen(200, 0, 0), Seen(2900, 0, 0));
  Lay(1, Seen(200, 0, 1500), Seen(2900, 0, 1500));
  Lay(2, Seen(0, 200, 0), Seen(0, 1900, 0));
  Lay(3, Seen(0, 200, 1500), Seen(0, 1900, 1500));
  Check(BarsFit(View, Bars), 'the edges fit, too');
  View := UsualView(Ratio);
  Check(not BarsFit(View, Bars) and BarsFit(View, BarsOf(View)), 'another view at first');
  Check((View.Ways[0].Z < 0) and (View.Ways[1].Z < 0) and (View.Ways[0].X > 0) and
    (View.Ways[1].X < 0) and (View.Ways[2].Y > 0), 'a corner that comes to the viewer');
  Check(TurnToBars(View, Bars), 'the bars tell the camera');
  CheckNear(1.25, View.Focal, 1e-6, 'how much it saw');
  View.Origin := Seen(0, 0, 0);
  Check(AlongAxis(View, 2, Seen(0, 0, 1500), Height) and (Height > 0),
    'a place on the axis');
  { As large as the box is }
  View.Size := View.Size * 1500 / Height;
  CheckNear(0, Length3(Sub3(CameraOf(View, NoPlace3).Eye, Taken.Eye)), 1e-3, 'the eye');
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Watcher := TWatcher.Create;
  Bitmap := TBitmap.Create;
  Png := TPngImage.Create;
  Stream := TBytesStream.Create;
  Match := TSketchPhotoMatch.Create(Form);
  try
    Bitmap.SetSize(160, 120);
    Bitmap.Canvas.Brush.Color := $0060A0E0;
    Bitmap.Canvas.FillRect(Rect(0, 0, 160, 60));
    Bitmap.Canvas.Brush.Color := $0060C060;
    Bitmap.Canvas.FillRect(Rect(0, 60, 160, 120));
    Png.Assign(Bitmap);
    Png.SaveToStream(Stream);
    Photo := Copy(Stream.Bytes, 0, Stream.Size);
    Modeler.Clear;
    Modeler.HomeView;
    Model := Modeler.Model;
    Match.New('사진', Photo);
    Check(not Match.Active, 'nothing without a model');
    Match.Modeler := Modeler;
    Match.OnChange := Watcher.Changed;
    Check(not Match.Edit(1) and (Match.ShownPhoto = 0), 'nothing to match');
    Modeler.Navigation := snOrbit;
    Match.New('사진', Photo);
    Check(Match.Active and (Match.Scene = 1) and (Model.NumScenes = 1) and
      (Model.Scenes[1].Name = '사진') and (Modeler.Guest = Match) and
      (Modeler.Navigation = snNone) and (Watcher.Changes > 0), 'a new scene to match');
    Check((Length(Model.Style.Marks) = 1) and (Model.Style.Marks[0].Layout = mlFrame),
      'one sees the photo');
    Check(Modeler.ToolHint = Match.Hint, 'it tells what to do');
    { Only the photo moves. }
    Eye := Modeler.Camera.Eye;
    Pull(MatchPoint(0.7, 0.05), MatchPoint(0.9, 0.2), mbMiddle);
    CheckNear(0, Length3(Sub3(Modeler.Camera.Eye, Eye)), 1e-6, 'the eye stays');
    Check(Match.Active, 'it goes on');
    { A bar with the mouse, and all of them }
    Pull(Match.Match.Bars[0][1], MatchPoint(Match.Match.Bars[0][1].X,
      Match.Match.Bars[0][1].Y + 0.03));
    Check(Length3(Sub3(Modeler.Camera.Eye, Eye)) > 10, 'a bar moves the camera');
    Bad := Bars;
    Bad[1] := Bad[2];
    Eye := Modeler.Camera.Eye;
    Match.SetBars(Bad);
    Check(not Match.Fits and (Length3(Sub3(Modeler.Camera.Eye, Eye)) < 1e-6),
      'no camera for these');
    Match.SetBars(Bars);
    Check(Match.Fits, 'one for the real edges');
    CheckNear(Taken.FieldOfView, Modeler.Camera.FieldOfView, 1e-4, 'its field of view');
    CheckNear(0, Length3(Sub3(Modeler.Camera.Forward,
      Normalize3(Sub3(Taken.Target, Taken.Eye)))), 1e-6, 'where it looks');
    { The origin, and then the height of the box }
    Pull(Match.View.Origin, Seen(0, 0, 0));
    CheckNear(Seen(0, 0, 0).X, Match.View.Origin.X, 0.005, 'the origin goes along');
    Check(PlaceOnAxis(Match.View, 2, 1500, Bad[0][0]), 'where the height is now');
    Pull(Bad[0][0], Seen(0, 0, 1500));
    CheckNear(0, Length3(Sub3(Modeler.Camera.Eye, Taken.Eye)), 150, 'the real eye');
    { The same without the mouse }
    View := Match.View;
    View.Origin := Seen(0, 0, 0);
    Check(MeasureView(View, 2, Seen(0, 0, 1500), 750), 'half as large');
    Match.SetView(View);
    CheckNear(0, Length3(Sub3(Modeler.Camera.Eye, Scale3(Taken.Eye, 0.5))), 0.1, 'and as near');
    Check(Match.Fits and (Match.Match.Bars[0][0].X = Bars[0][0].X), 'the bars still fit');
    Check(MeasureView(View, 2, Seen(0, 0, 1500), 1500), 'the real height');
    Match.SetView(View);
    CheckNear(0, Length3(Sub3(Modeler.Camera.Eye, Taken.Eye)), 0.1, 'and eye');
    Check(not MeasureView(View, 2, View.Origin, 1500) and
      not MeasureView(View, 2, Seen(0, 0, 1500), 0), 'which needs a length');
    SavePicture('photo-match');
    Match.Grid := mgInside;
    Match.Planes := [mpRedGreen, mpRedBlue, mpGreenBlue];
    Match.Spacing := 500;
    SavePicture('photo-match-inside');
    Match.ShowModel := False;
    SavePicture('photo-match-alone');
    Match.ShowModel := True;
    Eye := Modeler.Camera.Eye;
    Match.Finish;
    Check(not Match.Active and (Modeler.Guest = nil) and (Modeler.ToolHint <> ''),
      'the tools are back');
    CheckNear(0, Length3(Sub3(Model.Scenes[1].View.Camera.Eye, Eye)), 1e-6,
      'the scene has the camera');
    Check((Model.Scenes[1].Match.Grid = mgInside) and (Model.Scenes[1].Match.Spacing = 500) and
      (Match.ShownPhoto = 1), 'and what was chosen');
    Modeler.Editor.Undo;
    Check(Model.Scenes[1].Match.Grid = mgOutside, 'one step');
    Modeler.Editor.Redo;
    { Again, and through a file }
    FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'photo-match.ask';
    Modeler.SaveToFile(FileName);
    Modeler.LoadFromFile(FileName);
    DeleteFile(FileName);
    Check(Model.Scenes[1].Match.HasBars and
      (Model.Scenes[1].Match.Planes = [mpRedGreen, mpRedBlue, mpGreenBlue]) and
      (Pointer(Model.Scenes[1].Match.Image) = Pointer(Model.Scenes[1].View.Style.Marks[0].Image)),
      'the file has it');
    Check(Match.Edit(1), 'goes on later');
    CheckNear(Bars[3][1].Y, Match.Match.Bars[3][1].Y, 1e-9, 'with the same bars');
    Match.Grid := mgAbove;
    Match.Cancel;
    Check(not Match.Active and (Model.Scenes[1].Match.Grid = mgInside), 'given up');
    { Whoever turns the camera ends it. }
    Match.Edit(1);
    Modeler.SetStandardView(svTop);
    Check(not Match.Active and (Match.ShownPhoto = 0), 'ended by another view');
    { With the exact camera, a box and what is seen of it }
    Match.Edit(1);
    Match.Finish;
    Modeler.Editor.BeginStep;
    Model.DrawPath([Vector3(0, 0, 0), Vector3(3000, 0, 0), Vector3(3000, 2000, 0),
      Vector3(0, 2000, 0)], True, False);
    Modeler.Editor.EndStep;
    Modeler.Editor.BeginStep;
    Model.PushPull(0, 1500);
    Modeler.Editor.EndStep;
    Model.SelectNone;
    Check(not Match.CoversMaterials, 'nothing to be asked');
    Check(Match.ProjectPhoto(False, False) = 3, 'three sides are seen');
    Check((PaintedFaces = 3) and (Model.NumMaterials = 1) and
      (Model.Materials[1].Name = '사진'), 'painted with the photo');
    Taken := Model.Scenes[1].View.Camera;
    Painted := -1;
    for I := 0 to Model.NumFaces - 1 do
      if Model.Faces[I].Normal.X < -0.9 then Painted := I;
    Check(Model.TextureOf(Painted, False, Map) and Model.IsProjected(Painted, False),
      'the photo lies on the side');
    CheckNear(Seen(0, 2000, 1500).X / Ratio, (Map[1] * 2000 + Map[2] * 1500 + Map[3]) /
      (Map[9] * 2000 + Map[10] * 1500 + Map[11]), 1e-9, 'where the camera saw it');
    Check(Match.CoversMaterials and (Match.ProjectPhoto(False, False) = 0) and
      (Match.ProjectPhoto(True, False) = 3) and (Model.NumMaterials = 1),
      'again only when it may');
    SavePicture('photo-match-painted');
    { The ground around the box }
    Modeler.Editor.Undo;
    Modeler.Editor.Undo;
    Check(PaintedFaces = 0, 'two steps');
    Modeler.Editor.BeginStep;
    Model.DrawPath([Vector3(-3000, -3000, 0), Vector3(9000, -3000, 0),
      Vector3(9000, 9000, 0), Vector3(-3000, 9000, 0)], True, False);
    Modeler.Editor.EndStep;
    Whole := Model.NumFaces;
    Match.ProjectPhoto(True, True);
    Check((Model.NumFaces = Whole + 1) and (PaintedFaces = 4),
      'the ground is cut where the box covers it');
    CheckNear(104.68e6, PaintedArea, 0.1e6, 'and only the rest is painted');
    SavePicture('photo-match-trimmed');
    if CanDraw then
    begin
      Modeler.CopyTo(Bitmap);
      Check(Bitmap.Canvas.Pixels[60, 60] = $0060A0E0, 'the photo is behind the model');
      { The scene goes, and the style stays as it was. }
      Modeler.Editor.BeginStep;
      Model.RemoveScene(1);
      Modeler.Editor.EndStep;
      Modeler.CopyTo(Bitmap);
      Check(Bitmap.Canvas.Pixels[60, 60] <> $0060A0E0, 'no photo without its scene');
      Modeler.Editor.Undo;
      Modeler.CopyTo(Bitmap);
      Check(Bitmap.Canvas.Pixels[60, 60] = $0060A0E0, 'it is there again');
    end;
  finally
    Match.Free;
    Stream.Free;
    Png.Free;
    Bitmap.Free;
    Watcher.Free;
    Modeler.Clear;
    Modeler.HomeView;
  end;
end;

procedure TestReport;
var
  Report: TSketchReport;
  Model: TSketchModel;
  Style: TReportStyle;
  Table: TReportTable;
  Place: TPlace3;
  Material: TSketchMaterial;
  FileName: string;
  Lines: TStringList;
  I: Integer;

  function Row(const Table: TReportTable; Index: Integer): string;
  begin
    Result := '';
    if Index < Length(Table.Rows) then Result := string.Join('|', Table.Rows[Index]);
  end;

  { The same report with one column after the component }
  function Column(Field: TReportField; Sum: TReportSum): string;
  begin
    Style := DefaultReport;
    SetLength(Style.Columns, 2);
    Style.Columns[1].Field := Field;
    Style.Columns[1].Sum := Sum;
    Report.Style := Style;
    Result := Row(Report.Table, 1);
  end;

begin
  Report := TSketchReport.Create(Form);
  Lines := TStringList.Create;
  try
    Check(Report.Table.Rows = nil, 'no report without a model');
    Report.Modeler := Modeler;
    Modeler.Clear;
    Model := Modeler.Model;
    Table := Report.Table;
    Check((Length(Table.Rows) = 1) and (Length(Table.Titles) = 9) and
      (Table.Rows[0][1] = '1') and (Table.Rows[0][2] = '모델'), 'only the model itself');
    { Two legs in a group, one of them twice as high, and a third one beside it }
    Modeler.Editor.BeginStep;
    Model.DrawPath([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 200, 0),
      Vector3(0, 200, 0)], True, False);
    Modeler.Editor.EndStep;
    Modeler.Editor.BeginStep;
    Model.PushPull(0, 700);
    Modeler.Editor.EndStep;
    Model.SelectAll;
    Modeler.Editor.MakePart(False, 'Leg');
    Place := NoPlace3;
    Place.Origin := Vector3(1000, 0, 0);
    Place.Z := Vector3(0, 0, 2);
    Modeler.Editor.BeginStep;
    Material := Default(TSketchMaterial);
    Material.Name := 'Oak';
    Material.Opacity := 1;
    Model.PaintPlace(0, Model.AddMaterial(Material));
    Model.AddPlaced(False, 'Leg', Model.Parts[0].Content, Place);
    Modeler.Editor.EndStep;
    Model.SelectAll;
    Modeler.Editor.MakePart(True, 'Table, "small"');
    Model.SelectNone;
    Modeler.Editor.BeginStep;
    Place := NoPlace3;
    Place.Origin := Vector3(5000, 0, 0);
    Model.AddPlaced(False, 'Leg', Model.Parts[0].Content, Place);
    Model.TagSelected(Model.AddTag('Wood'));
    Modeler.Editor.EndStep;
    Report.Style := DefaultReport;
    Table := Report.Table;
    Check(Length(Table.Rows) = 2, 'a row for each component');
    Check((Table.Rows[0][0] = '') and (Table.Rows[0][1] = '2') and
      (Table.Rows[0][2] = 'Table, "small", 모델'), 'the model and the group: ' + Row(Table, 0));
    Check(Row(Table, 1) =
      'Leg|3|Leg|Wood, 태그 없음|Oak|100.0 mm|200.0 mm|700.0 mm|0.014 m³, 0.028 m³',
      'the legs: ' + Row(Table, 1));
    Check(Column(rfVolume, rsTotal) = 'Leg|0.056 m³', 'all volumes ' + Column(rfVolume,
      rsTotal));
    Check(Column(rfVolume, rsCounts) = 'Leg|0.014 m³ (2), 0.028 m³ (1)', 'how often');
    Check(Column(rfVolume, rsSubtotals) = 'Leg|0.028 m³, 0.028 m³', 'the sum of each');
    Check(Column(rfLevel, rsValues) = 'Leg|2, 3', 'the levels');
    Check(Column(rfX, rsValues) = 'Leg|0.0 mm, 1000.0 mm, 5000.0 mm', 'the places');
    Check(Column(rfPath, rsValues) = 'Leg|Leg, Table, "small"/Leg', 'the ways');
    { Some levels, and what is selected }
    Style := DefaultReport;
    Style.Levels := '3-';
    Report.Style := Style;
    Table := Report.Table;
    Check((Length(Table.Rows) = 1) and (Table.Rows[0][1] = '2'), 'only what is deep');
    Check(HasLevel('1-3, 5', 3) and HasLevel('1-3, 5', 5) and not HasLevel('1-3, 5', 4) and
      HasLevel('', 9) and not HasLevel('x', 1), 'the numbers of levels');
    Style.Levels := '';
    Style.OnlySelected := True;
    Style.OwnUnits := True;
    Style.Units.LengthUnit := luMeter;
    Style.Units.Precision := 2;
    Style.Columns[0].Title := 'Part';
    Report.Style := Style;
    Table := Report.Table;
    Check((Length(Table.Rows) = 1) and (Table.Rows[0][1] = '1') and
      (Table.Rows[0][7] = '0.70 m') and (Table.Titles[0] = 'Part'),
      'what is selected, in meters: ' + Row(Table, 0));
    { It can be kept. }
    Check(ReportStyleToText(TextToReportStyle(ReportStyleToText(Style))) =
      ReportStyleToText(Style), 'the style there and back');
    Check((TextToReportStyle(ReportStyleToText(Style)).Columns[0].Title = 'Part') and
      TextToReportStyle(ReportStyleToText(Style)).OnlySelected, 'with everything');
    try
      TextToReportStyle('{"columns": 3}');
      Check(False, 'this is no style');
    except
      on ESketchError do Check(True, '');
    end;
    Report.Style := DefaultReport;
    FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'report.csv';
    Report.SaveToFile(FileName);
    Check(ReadFile(FileName)[0] = $EF, 'a file that tells its letters');
    Lines.LoadFromFile(FileName);
    DeleteFile(FileName);
    Check((Lines.Count = 3) and (Pos(',"Table, ""small"", 모델",', Lines[1]) > 0) and
      (Pos('"1100.0 mm, 5100.0 mm"', Lines[1]) > 0), 'for spreadsheets: ' + Lines.Text);
    { Many of them }
    Modeler.Editor.BeginStep;
    for I := 1 to 2000 do
      Model.AddPlaced(False, 'Part ' + IntToStr(I mod 7), Model.Parts[0].Content, Place);
    Modeler.Editor.EndStep;
    Table := Report.Table;
    Check((Length(Table.Rows) = 9) and (Table.Rows[8][1] = '285'), 'many parts');
  finally
    Lines.Free;
    Report.Free;
    Modeler.Clear;
  end;
end;

{ The picture of a template shows nothing of the model that is open. }
procedure CheckTemplatePicture(List: TSketchTemplates);
var
  Before, After: TBitmap;
  Drawing: TSketchDrawing;
  X, Y, Different: Integer;
begin
  if not CanDraw then Exit;
  Before := TBitmap.Create;
  After := TBitmap.Create;
  try
    Modeler.Clear;
    List.TakePicture(0, Before, 320, 200);
    Drawing := Default(TSketchDrawing);
    Drawing.Name := 'Plan';
    Drawing.Width := 1;
    Drawing.Height := 1;
    Drawing.Across := Vector3(1, 0, 0);
    Drawing.Up := Vector3(0, 1, 0);
    SetLength(Drawing.Lines, 1);
    Drawing.Lines[0] := Default(TDrawingLine);
    Drawing.Lines[0].X2 := 3000;
    Modeler.Model.BeginChange;
    Modeler.Model.AddDrawing(Drawing);
    { It would leave nothing of the person. }
    Modeler.Model.AddSection(NewSection(Vector3(0, 0, 0), Vector3(1, 0, 0)));
    Modeler.Model.EndChange;
    Modeler.Editor.FollowStyle;
    List.TakePicture(0, After, 320, 200);
    Different := 0;
    for Y := 0 to 199 do
      for X := 0 to 319 do
        if Before.Canvas.Pixels[X, Y] <> After.Canvas.Pixels[X, Y] then Inc(Different);
    Check(Different = 0, Format('%d pixels of the model in a picture', [Different]));
  finally
    Before.Free;
    After.Free;
    Modeler.Clear;
  end;
end;

{ Several models in one control }
procedure TestDocuments;
var
  Documents: TSketchDocuments;
  Tabs: TSketchDocumentTabs;
  Tour: TSketchTour;
  Match: TSketchPhotoMatch;
  Host: TWidgetHost;
  Watcher: TWatcher;
  Eye: TVector3;
  First, Again: TBitmap;
  Bitmap: TBitmap;
  Png: TPngImage;
  Stream: TBytesStream;

  function Model: TSketchModel;
  begin
    Result := Modeler.Model;
  end;

  procedure MakeBox(Size: Double; const Color: TColor);
  var
    Material: TSketchMaterial;
    I: Integer;
  begin
    Modeler.Editor.BeginStep;
    Model.DrawPath([Vector3(0, 0, 0), Vector3(Size, 0, 0), Vector3(Size, Size, 0),
      Vector3(0, Size, 0)], True, False);
    Model.PushPull(0, Size);
    Material := Default(TSketchMaterial);
    Material.Name := 'M';
    Material.Color := LongWord(Color);
    Material.Opacity := 1;
    Model.AddMaterial(Material);
    for I := 0 to Model.NumFaces - 1 do
      Model.PaintFace(I, 1, False);
    Modeler.Editor.EndStep;
  end;

  procedure Click(const R: TRect; ToX: Integer = -1);
  var
    X, Y: Integer;
  begin
    X := (R.Left + R.Right) div 2;
    Y := (R.Top + R.Bottom) div 2;
    Host.MouseMove([], X, Y);
    Host.MouseDown(mbLeft, [ssLeft], X, Y);
    if ToX >= 0 then
    begin
      Host.MouseMove([ssLeft], ToX, Y);
      X := ToX;
    end;
    Host.MouseUp(mbLeft, [], X, Y);
  end;

  function SameBitmaps(A, B: TBitmap): Boolean;
  var
    X, Y: Integer;
  begin
    Result := (A.Width = B.Width) and (A.Height = B.Height);
    for Y := 0 to A.Height - 1 do
      for X := 0 to A.Width - 1 do
        if A.Canvas.Pixels[X, Y] <> B.Canvas.Pixels[X, Y] then Exit(False);
  end;

begin
  Modeler.Clear;
  Modeler.HomeView;
  Modeler.ForgetCameras;
  Watcher := TWatcher.Create;
  First := TBitmap.Create;
  Again := TBitmap.Create;
  Tour := TSketchTour.Create(Form);
  Match := TSketchPhotoMatch.Create(Form);
  Documents := TSketchDocuments.Create(Form);
  Tabs := TSketchDocumentTabs.Create(Form);
  try
    Check((Documents.Count = 1) and (Documents.Add = nil), 'one without a control');
    Tour.Modeler := Modeler;
    Match.Modeler := Modeler;
    Documents.Modeler := Modeler;
    Documents.Tour := Tour;
    Documents.OnChange := Watcher.Changed;
    Check(Documents.Current.IsBlank and (Documents.Current.Title = '제목 없음'), 'a new one');
    { Two models, each with its own steps }
    MakeBox(1000, clRed);
    Model.AddScene(1, Model.TakeScene('A', TakeCamera(Modeler.Camera)));
    Tour.Current := 1;
    Modeler.KeepCamera;
    Modeler.Camera.LookAt(Vector3(4000, -3000, 2500), Vector3(500, 500, 500));
    Modeler.CameraChanged;
    Eye := Modeler.Camera.Eye;
    Modeler.Editor.TakePicture(First, 160, 120);
    Check(Documents.Current.HasChanges and not Documents.Current.IsBlank, 'which has changed');
    Documents.Current.FileName := '/a/House.ask';
    Documents.Current.MarkSaved;
    Check((Documents.Current.Title = 'House') and not Documents.Current.HasChanges, 'saved');
    Check(Documents.Add = Documents.Current, 'another one');
    Check((Documents.Count = 2) and (Documents.Index = 1) and (Model.NumFaces = 0) and
      (Model.NumMaterials = 0) and not Model.CanUndo and (Tour.Current = 0) and
      not Modeler.HasPreviousCamera and Documents.Current.IsBlank, 'is empty');
    Check((Documents[0].Title = 'House') and not Documents[0].HasChanges, 'the first one waits');
    MakeBox(1000, clBlue);
    Modeler.Camera.LookAt(Eye, Vector3(500, 500, 500));
    Modeler.CameraChanged;
    Check(Documents.Current.HasChanges and not Documents[0].HasChanges, 'only this has changed');
    Model.SelectAll;
    Modeler.Editor.Copy;
    Model.SelectNone;
    Check(Modeler.Editor.TakePicture(Again, 160, 120) = CanDraw, 'a picture');
    Check(not CanDraw or not SameBitmaps(First, Again), 'it is blue');
    Documents.Index := 0;
    Check((Model.NumFaces = 6) and (Model.Materials[1].Color = LongWord(clRed)) and
      Model.CanUndo and (Tour.Current = 1) and Modeler.HasPreviousCamera and
      (Length3(Sub3(Eye, Modeler.Camera.Eye)) < 1e-9), 'the first one is back');
    Modeler.Editor.TakePicture(Again, 160, 120);
    Check(not CanDraw or SameBitmaps(First, Again), 'as red as before');
    Check(not Documents.Current.HasChanges and Documents[1].HasChanges, 'and as it was saved');
    Modeler.Editor.Undo;
    Check((Model.NumFaces = 0) and Documents.Current.HasChanges, 'its last step');
    Documents.ShowNext;
    Check((Model.NumFaces = 6) and not Model.CanRedo, 'the other one keeps its own');
    Documents.ShowNext;
    Check((Documents.Index = 0) and Model.CanRedo, 'around');
    Modeler.Editor.Redo;
    Check(not Documents.Current.HasChanges, 'as saved again');
    Documents.ShowNext(True);
    Check(Documents.Index = 1, 'back');

    { A photo that is matched is done when its model goes. }
    Bitmap := TBitmap.Create;
    Png := TPngImage.Create;
    Stream := TBytesStream.Create;
    try
      Bitmap.SetSize(40, 30);
      Png.Assign(Bitmap);
      Png.SaveToStream(Stream);
      Match.New('photo', Stream.Bytes);
    finally
      Stream.Free;
      Png.Free;
      Bitmap.Free;
    end;
    Check(Match.Active, 'a photo');
    Documents.Index := 0;
    Check(not Match.Active and (Modeler.Guest = nil) and (Model.NumScenes = 1) and
      (Model.Scenes[1].Match.Image = nil), 'it stays in its model');
    Check(not Documents.Current.HasChanges, 'and not in this one');

    { The files }
    Check((Documents.IndexOfFile('/a/b/../House.ask') = 0) and
      (Documents.IndexOfFile('/a/Other.ask') = -1), 'the file of one');
    Watcher.Changes := 0;
    Documents.Add.FileName := '/a/C.ask';
    Check((Documents.Index = 1) and (Documents.Count = 3) and (Watcher.Changes > 0),
      'right behind the one that was shown');
    Documents.Move(1, 2);
    Check((Documents.Index = 2) and (Documents[1].FileName = '') and
      (Documents[2].Title = 'C'), 'another order');

    { The tabs }
    Tabs.Parent := Form;
    Tabs.SetBounds(0, 0, 600, 28);
    Tabs.Documents := Documents;
    Host := (Tabs.Widget as THeadlessWidget).Host;
    Click(Tabs.TabRect(0));
    Check(Documents.Index = 0, 'a click');
    Click(Tabs.TabRect(0), Tabs.TabRect(2).Right - 5);
    Check((Documents.Index = 2) and (Documents[2].Title = 'House') and (Documents[0].Title =
      '제목 없음') and (Model.NumFaces = 6), 'pulled to the end');
    Click(Tabs.TabRect(2), 3);
    Check((Documents.Index = 0) and (Documents[1].Title = '제목 없음') and
      (Documents[2].Title = 'C'), 'and back');
    Click(Tabs.TabRect(3));
    Check((Documents.Count = 4) and (Documents.Index = 1), 'the button makes a new one');
    Click(Tabs.CloseRect(3));
    Check((Documents.Count = 3) and (Documents.Index = 1) and
      (Documents.IndexOfFile('/a/C.ask') = -1), 'one that waits is closed');
    Click(Tabs.CloseRect(1), 5);
    Check((Documents.Count = 3) and (Documents.Index = 1), 'only when the mouse stays');
    Click(Tabs.CloseRect(1));
    Check((Documents.Count = 2) and (Documents.Index = 1) and (Model.NumFaces = 6) and
      (Model.Materials[1].Color = LongWord(clBlue)), 'the one behind is shown then');
    Click(Tabs.CloseRect(1));
    Check((Documents.Count = 1) and (Documents.Current.Title = 'House') and
      (Model.Materials[1].Color = LongWord(clRed)), 'or the one before');
    Tabs.Width := 60;
    Tabs.Follow;
    Check(Tabs.TabRect(0).Left = 0, 'the beginning is seen');
    Click(Tabs.CloseRect(0));
    Documents.Close(0);
    Check((Documents.Count = 1) and Documents.Current.IsBlank and (Model.NumFaces = 0) and
      not Model.CanUndo, 'after the last one an empty one');
    { What was copied goes from one to the other. }
    Modeler.Editor.Paste(True);
    Check((Model.NumFaces = 6) and (Model.Materials[1].Color = LongWord(clBlue)),
      'what was copied in another one');
    Modeler.Clear;
    Modeler.HomeView;
  finally
    Tabs.Free;
    Documents.Free;
    Match.Free;
    Tour.Free;
    Again.Free;
    First.Free;
    Watcher.Free;
  end;
end;

procedure TestTemplates;
const
  Leftovers: array[0..4] of string = ('our-house.ask', 'B.ask', 'broken.ask', 'note.txt',
    '.hidden.ask');
var
  List: TSketchTemplates;
  Folder: string;
  Bitmap: TBitmap;
  I, Mine: Integer;
  Units: TSketchUnits;
  Style: TSketchStyle;
  About: TSketchAbout;
  Eye: TVector3;
  Lines: TStringList;

  procedure CheckRefused(const Name, FileName, What: string);
  begin
    try
      List.Save(Name, '', FileName);
      Check(False, What);
    except
      on ESketchError do Check(True, '');
    end;
  end;

begin
  Folder := ParamStr(1) + '/templates';
  { Of an earlier run }
  for I := 0 to High(Leftovers) do
    DeleteFile(Folder + '/' + Leftovers[I]);
  RemoveDir(Folder);
  List := TSketchTemplates.Create(Form);
  Bitmap := TBitmap.Create;
  Lines := TStringList.Create;
  try
    Check((List.Count = 12) and (List.DefaultIndex = 0), 'the templates that are built in');
    for I := 0 to List.Count - 1 do
      Check((List.IndexOf(List[I].Key) = I) and (List[I].Name <> '') and (List[I].About <> ''),
        'a template has a key and a text');
    List.Start(0);
    List.TakePicture(0, Bitmap, 10, 10);
    Check(List.Save('A', '', '') = -1, 'nothing without a Modeler');
    List.Modeler := Modeler;
    { The first one is what Clear and HomeView make. }
    Modeler.HomeView;
    Eye := Modeler.Camera.Eye;
    Modeler.Camera.LookAt(Vector3(1, 2, 3), Vector3(4, 5, 6));
    List.Start(0);
    Check(Length3(Sub3(Eye, Modeler.Camera.Eye)) < 1e-6, 'the usual camera');
    Style := Modeler.Model.Style;
    Check((Style.BackColor = DefaultStyle.BackColor) and (Style.SkyColor = DefaultStyle.SkyColor)
      and (Style.GroundColor = DefaultStyle.GroundColor) and (Style.CutColor =
      DefaultStyle.CutColor) and (Style.Sky = DefaultStyle.Sky) and (Style.Ground =
      DefaultStyle.Ground) and (Style.Profiles = DefaultStyle.Profiles) and
      SameUnits(Modeler.Model.Units, Millimeters), 'the usual style and units');
    { Each has its picture, which leaves the model alone. }
    for I := 0 to List.Count - 1 do
    begin
      if not CanDraw then Break;
      List.TakePicture(I, Bitmap, 320, 200);
      Check((Bitmap.Width = 320) and (Bitmap.Height = 200), 'the picture of a template');
      Bitmap.SaveToFile(ParamStr(1) + Format('/template%.2d.bmp', [I]));
    end;
    Check(Length3(Sub3(Eye, Modeler.Camera.Eye)) < 1e-6, 'pictures leave the camera');
    CheckTemplatePicture(List);
    List.Start(List.IndexOf('plan-m'));
    Check((Modeler.Camera.Projection = pkParallel) and (Modeler.Camera.Forward.Z < -0.9999) and
      (Modeler.Camera.Up.Y > 0.999) and Modeler.Model.NoFigure and
      (Modeler.Model.Units.LengthUnit = luMeter), 'a plan');
    { A model as a template }
    CheckRefused('A', 'a', 'a template without a folder');
    List.Folder := Folder;
    Check(List.Count = 12, 'a folder that is not there');
    Modeler.Model.BeginChange;
    Modeler.Model.DrawPath([Vector3(0, 0, 0), Vector3(700, 0, 0), Vector3(700, 300, 0),
      Vector3(0, 300, 0)], True, False);
    Modeler.Model.EndChange;
    Units := Modeler.Model.Units;
    Units.LengthUnit := luCentimeter;
    Modeler.Model.Units := Units;
    Modeler.Camera.LookAt(Vector3(500, -900, 800), Vector3(300, 0, 0));
    Mine := List.Save(' 우리 집 ', '벽이 있는 설정', 'our/house.ask');
    Check((Mine = 12) and (List[Mine].Name = '우리 집') and (List[Mine].About = '벽이 있는 설정')
      and (List[Mine].FileName = Folder + '/our-house.ask') and FileExists(List[Mine].FileName),
      'a template of the user');
    Check((Modeler.Model.About.Title = '') and (Modeler.Model.About.Text = ''),
      'the model itself has no name');
    CheckRefused('  ', 'x', 'a template without a name');
    CheckRefused('A', ' .ask', 'a file without a name');
    { Others that are no templates }
    Lines.Text := 'nothing';
    Lines.SaveToFile(Folder + '/broken.ask');
    Lines.SaveToFile(Folder + '/note.txt');
    Lines.SaveToFile(Folder + '/.hidden.ask');
    List.Refresh;
    Check((List.Count = 13) and (List.IndexOf(List[12].Key) = 12), 'files that are no models');
    List.DefaultKey := List[12].Key;
    Modeler.Clear;
    Modeler.HomeView;
    List.StartDefault;
    Check((Modeler.Model.NumFaces = 1) and (Modeler.Model.Units.LengthUnit = luCentimeter) and
      (Length3(Sub3(Modeler.Camera.Eye, Vector3(500, -900, 800))) < 1e-6) and
      (Modeler.Model.About.Title = ''), 'a new model from a template of the user');
    Check(not Modeler.Model.CanUndo, 'nothing to undo in a new model');
    { The file can go away. }
    DeleteFile(List[12].FileName);
    try
      List.StartDefault;
      Check(False, 'a template whose file is gone');
    except
      on ESketchError do Check(Modeler.Model.NumFaces = 1, 'the model stays');
    end;
    List.Remove(12);
    Check((List.Count = 12) and (List.DefaultKey = '') and (List.DefaultIndex = 0),
      'a template that is removed');
    try
      List.Remove(3);
      Check(False, 'a template that is built in is removed');
    except
      on ESketchError do Check(List.Count = 12, 'those that are built in stay');
    end;
    { What a model tells about itself is kept in its file. }
    Check(List.Save('B', 'C', '') = 12, 'a file that is named as the template');
    Modeler.LoadFromFile(List[12].FileName);
    Check((Modeler.Model.About.Title = 'B') and (Modeler.Model.About.Text = 'C'),
      'name and text in a file');
    About.Title := '집';
    About.Text := '두 줄로'#10'적은 설명';
    Modeler.Editor.SetAbout(About);
    Check((Modeler.Model.About.Title = '집') and (Modeler.Model.About.Text = About.Text),
      'and others');
  finally
    Lines.Free;
    Bitmap.Free;
    List.Free;
    Modeler.Clear;
    Modeler.Model.NoFigure := False;
    Modeler.HomeView;
  end;
end;

{ The numbers of patterns, and what comes out of files }
procedure TestPatterns;
const
  { A square of 254 }
  Size = 254;
var
  Hatch: TSketchHatch;
  Read: TSketchHatches;
  Pieces: THatchPieces;
  Square: array[0..7] of TVector3;
  List: TStringList;
  Bitmap: TBitmap;
  Name: string;
  I: Integer;
  Long: Double;
begin
  Square[0] := Vector3(0, 0, 0);
  Square[1] := Vector3(Size, 0, 0);
  Square[2] := Square[1];
  Square[3] := Vector3(Size, 0, Size);
  Square[4] := Square[3];
  Square[5] := Vector3(0, 0, Size);
  Square[6] := Square[5];
  Square[7] := Square[0];
  Read := ReadPattern('; Words'#10'*ONE, first'#10'0, 0,0.5, 0,1'#10'*EMPTY'#10'*TWO'#10 +
    '0, 0,0.5, 0.5,1, 1,-1 ; more'#10'wrong, 1'#10'90, 0.5,0, 0,2, -0.5,0,-0.5');
  Check((Length(Read) = 2) and (Read[0].Name = 'ONE') and (Read[1].Name = 'TWO') and
    (Length(Read[1].Lines) = 2), 'the patterns of a file');
  Check((Length(Read[1].Lines[0].Dashes) = 2) and (Length(Read[1].Lines[1].Dashes) = 2) and
    (Read[1].Lines[1].Dashes[0] = 0) and SameValue(Read[1].Lines[1].Dashes[1], 1) and
    SameValue(Read[1].Lines[1].Y, 0.5), 'a gap at the beginning of a line');
  Hatch := Read[0];
  Pieces := HatchPieces(Hatch, Square[0], Vector3(0, 1, 0), Square);
  Check(Length(Pieces) = 10, 'ten lines');
  Hatch.ScaleY := 2;
  Pieces := HatchPieces(Hatch, Square[0], Vector3(0, 1, 0), Square);
  Check(Length(Pieces) = 5, 'five lines of twice the size');
  Check(SameValue(Pieces[0].A.Z, 25.4, 1e-6) and SameValue(Pieces[0].B.X, Size, 1e-6) and
    SameValue(Pieces[0].A.Y, 0, 1e-6), 'where a line is');
  { It turns before it gets its scale. }
  Hatch.Angle := 45;
  Pieces := HatchPieces(Hatch, Square[0], Vector3(0, 1, 0), Square);
  Check(SameValue((Pieces[0].B.Z - Pieces[0].A.Z) / (Pieces[0].B.X - Pieces[0].A.X), 2, 1e-6),
    'a line that is turned and stretched');
  Hatch := Read[1];
  SetLength(Hatch.Lines, 1);
  Pieces := HatchPieces(Hatch, Square[0], Vector3(0, 1, 0), Square);
  Long := 0;
  for I := 0 to High(Pieces) do
    Long := Long + Abs(Pieces[I].B.X - Pieces[I].A.X);
  Check(SameValue(Long, Size * 5, 1e-6), 'half of ten lines');
  Check(SameHatch(Read[0], Read[0]) and not SameHatch(Read[0], Read[1]), 'the same hatch');

  Name := ParamStr(1) + '/lines.pat';
  List := TStringList.Create;
  Bitmap := TBitmap.Create;
  try
    List.Text := ';%UNITS=MM'#10'*Lines'#10'0, 0,0, 0,25.4';
    List.SaveToFile(Name);
    Read := ReadHatches(Name);
    Check((Length(Read) = 1) and SameValue(Read[0].Lines[0].Across, 1) and
      (Read[0].ScaleX = 10), 'a file in millimeters');
    List.Text := 'nothing';
    List.SaveToFile(Name);
    I := 0;
    try
      ReadHatches(Name);
    except
      on ESketchError do Inc(I);
    end;
    try
      ReadHatches(ParamStr(1) + '/missing.skh');
    except
      on ESketchError do Inc(I);
    end;
    Check(I = 2, 'files that are no hatches');
    if CanDraw then
    begin
      DrawHatch(UsualHatches[4], Bitmap, 45, 45);
      Check((Bitmap.Canvas.Pixels[5, 44] = clBlack) and (Bitmap.Canvas.Pixels[5, 40] = clWhite) and
        (Bitmap.Canvas.Pixels[5, 34] = clBlack),
        'the sample of a grid');
    end;
  finally
    Bitmap.Free;
    List.Free;
  end;
end;

{ All samples below one another }
procedure SaveSamples;
var
  All, One: TBitmap;
  Usual: TSketchHatches;
  I: Integer;
begin
  if not CanDraw then Exit;
  Usual := UsualHatches;
  All := TBitmap.Create;
  One := TBitmap.Create;
  try
    All.SetSize(5 * 130, 4 * 90);
    for I := 0 to High(Usual) do
    begin
      DrawHatch(Usual[I], One, 120, 80);
      All.Canvas.Draw((I mod 5) * 130, (I div 5) * 90, One);
    end;
    All.SaveToFile(ParamStr(1) + '/samples.bmp');
  finally
    One.Free;
    All.Free;
  end;
end;

procedure TestHatchList;
var
  List: TSketchHatchList;
  Model: TSketchModel;
  Material: TSketchMaterial;
  Usual: TSketchHatches;
  New: TSketchHatch;
begin
  Usual := UsualHatches;
  Modeler.Clear;
  Model := Modeler.Model;
  List := TSketchHatchList.Create(Form);
  try
    List.Parent := Form;
    List.SetBounds(0, 0, 200, 600);
    List.Modeler := Modeler;
    Check((List.Items.Count = 21) and (List.NumInModel = 0) and (List.Chosen = nil),
      'none and the usual ones');
    List.ItemIndex := 1;
    Check(SameHatches(List.Chosen, [Usual[0]]), 'the first one');
    Check(not List.GiveSelected, 'nothing is selected');
    Model.BeginChange;
    Model.AddSection(NewSection(Vector3(0, 0, 100), Vector3(0, 0, 1)));
    Material := Default(TSketchMaterial);
    Material.Name := 'M';
    Material.Opacity := 1;
    Model.AddMaterial(Material);
    Model.SelectAll;
    Model.EndChange;
    Check(List.GiveSelected and SameHatches(Model.Sections[0].Hatch, [Usual[0]]),
      'the hatch of a section');
    Check((List.NumInModel = 1) and (List.Items.Count = 21), 'one in the model');
    List.ItemIndex := 3;
    List.GiveMaterial(1);
    Check(SameHatches(Model.Materials[1].Hatch, List.Chosen) and (List.NumInModel = 2),
      'the hatch of a material');
    Model.Undo;
    List.UpdateHatches;
    Check((Model.Materials[1].Hatch = nil) and (List.NumInModel = 1), 'undone');
    { The one of the section is also that of the style. }
    List.Chosen := [Usual[0]];
    List.GiveStyle;
    Check(SameHatches(Model.Style.Hatch, [Usual[0]]) and (List.NumInModel = 1),
      'the hatch of the style');
    New := Usual[0];
    New.Name := 'Mine';
    New.Color := clYellow;
    New.ScaleX := 20;
    List.ChangeChosen(New);
    Check(SameHatches(List.Chosen, [New]) and SameHatches(Model.Sections[0].Hatch, [New]) and
      SameHatches(Model.Style.Hatch, [New]) and (Model.Style.CutColor = clYellow) and
      (List.NumInModel = 1) and (List.Items.Count = 22), 'a hatch that is changed');
    List.ItemIndex := 5;
    New.Name := 'Other';
    List.ChangeChosen(New);
    Check((List.NumInModel = 1) and (List.Items.Count = 23) and
      (List.Items[List.ItemIndex] = 'Other'), 'a changed one that is not in the model');
    { Files }
    Modeler.SaveToFile(ParamStr(1) + '/hatches.ask');
    Modeler.Clear;
    List.UpdateHatches;
    Check(List.NumInModel = 0, 'an empty model');
    Modeler.LoadFromFile(ParamStr(1) + '/hatches.ask');
    List.UpdateHatches;
    New.Name := 'Mine';
    Check((List.NumInModel = 1) and SameHatches(Modeler.Model.Sections[0].Hatch, [New]) and
      SameHatches(Modeler.Model.Style.Hatch, [New]), 'a hatch in a file');
  finally
    List.Free;
    Modeler.Clear;
    Modeler.HomeView;
  end;
end;

{ All groups and components as a tree }
procedure TestOutline;
var
  Before: Integer;
  Tree: TSketchOutline;
  Model: TSketchModel;

  procedure AddBox(X: Double; IsGroup: Boolean; const Name: string);
  begin
    Model.SelectNone;
    Model.BeginChange;
    Model.DrawPath([Vector3(X, 0, 0), Vector3(X + 500, 0, 0), Vector3(X + 500, 500, 0),
      Vector3(X, 500, 0)], True, False);
    Model.EndChange;
    Model.BeginChange;
    Model.PushPull(0, 500);
    Model.EndChange;
    Model.SelectFace(0, True);
    Model.SelectConnected;
    Modeler.Editor.MakePart(IsGroup, Name);
  end;

  function Names: string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to Tree.Count - 1 do
    begin
      if I > 0 then Result := Result + ' ';
      Result := Result + StringOfChar('.', High(Tree.Rows[I].Path)) + Tree.Rows[I].Name;
      if Tree.Selected[I] then Result := Result + '*';
    end;
  end;

  procedure CheckNames(const Expected, What: string);
  begin
    Check(Names = Expected, Format('%s: expected "%s", got "%s"', [What, Expected, Names]));
  end;

  { The end of a row is its eye, and before the name is the triangle. }
  procedure Press(Row, X: Integer; Keys: TShiftState = []);
  var
    Host: TWidgetHost;
    Y: Integer;
  begin
    if X < 0 then X := Tree.Width + X;
    Y := (Row - Tree.TopIndex) * Tree.ItemHeight + 8;
    Host := (Tree.Widget as THeadlessWidget).Host;
    Host.MouseDown(mbLeft, Keys + [ssLeft], X, Y);
    Host.MouseUp(mbLeft, Keys, X, Y);
    Tree.UpdateOutline;
  end;

  procedure Drag(Row, Target: Integer);
  var
    Host: TWidgetHost;
  begin
    Host := (Tree.Widget as THeadlessWidget).Host;
    Host.MouseDown(mbLeft, [ssLeft], 80, Row * Tree.ItemHeight + 8);
    Host.MouseMove([ssLeft], 82, Target * Tree.ItemHeight + 8);
    Host.MouseUp(mbLeft, [], 82, Target * Tree.ItemHeight + 8);
    Tree.UpdateOutline;
  end;

begin
  Modeler.Clear;
  Model := Modeler.Model;
  Tree := TSketchOutline.Create(Form);
  Tree.Parent := Form;
  Tree.SetBounds(0, 0, 220, 240);
  Tree.Modeler := Modeler;
  Check(Tree.Count = 0, 'an empty model has no rows');
  AddBox(0, True, 'Table');
  Modeler.Editor.MakePart(True, 'Room');
  AddBox(1000, False, 'Chair');
  Model.BeginChange;
  Model.CopySelected(Vector3(1000, 0, 0));
  Model.EndChange;
  Model.SelectNone;
  Tree.UpdateOutline;
  CheckNames('Chair Chair Room', 'in the order of their names');
  Press(2, 9);
  CheckNames('Chair Chair Room .Table', 'the triangle opens it');
  Press(3, 80);
  CheckNames('Chair Chair Room .Table*', 'selected inside');
  Check((Model.NumOpen = 1) and Model.Places[0].Selected, 'where the room is open');
  Press(0, 80);
  CheckNames('Chair* Chair Room .Table', 'back outside');
  Check(Model.NumOpen = 0, 'nothing is open');
  Press(1, 80, [ssCommand]);
  CheckNames('Chair* Chair* Room .Table', 'both of them');
  Press(0, 80, [ssCommand]);
  CheckNames('Chair Chair* Room .Table', 'without the first');
  Press(0, 80);
  Press(3, 80, [ssShift]);
  CheckNames('Chair Chair Room .Table*', 'not across a border');
  Press(0, 80);
  Press(2, 80, [ssShift]);
  CheckNames('Chair* Chair* Room* .Table', 'from the first to the last');
  Press(1, 80);
  CheckNames('Chair Chair* Room .Table', 'one of several');

  { The eye }
  Press(3, -8);
  Check(Tree.Rows[3].Hidden and not Tree.Rows[2].Hidden, 'hidden inside');
  CheckNames('Chair Chair* Room .Table', 'the selection stays');
  Modeler.Editor.Undo;
  Tree.UpdateOutline;
  Check(not Tree.Rows[3].Hidden, 'taken back');
  Press(2, -8);
  Check(Tree.Rows[2].Hidden and Tree.Rows[3].Off, 'with what is inside');
  Press(2, -8);

  { Names }
  Before := Model.Changes;
  Tree.EditName(2);
  Press(2, 80);
  Tree.EditName(3);
  Press(2, 80);
  Check(Model.Changes = Before, 'a name that stays is no change');
  Tree.EditName(3);
  (Tree.Controls[Tree.ControlCount - 1] as TEdit).Text := 'Desk';
  Press(2, 80);
  CheckNames('Chair Chair Room* .Desk', 'another name');
  Tree.Search := 'des';
  CheckNames('Room* .Desk', 'searched');
  Tree.Search := 'nothing';
  Check(Tree.Count = 0, 'not found');
  Tree.Search := '';
  CheckNames('Chair Chair Room* .Desk', 'all again');

  { Dragged }
  Drag(1, 2);
  CheckNames('Chair Room .Chair .Desk', 'into the room');
  Check(Tree.Rows[2].Path[0] = Tree.Rows[1].Path[0], 'and it is there');
  Drag(2, 7);
  CheckNames('Chair Chair* Room .Desk', 'and out again');
  { Two of them are no double click. }
  Sleep(600);
  Drag(2, 3);
  CheckNames('Chair Chair Room* .Desk', 'not into itself');
  Check(Pos('자기 자신', Modeler.Editor.Hint) > 0, 'which is told');
  Model.Clear;
  Tree.UpdateOutline;
  Check(Tree.Count = 0, 'empty again');
  Tree.Free;
  Modeler.Clear;
end;

{ The components of a model and of a folder }
procedure TestPartList;
var
  List: TSketchPartList;
  Model, Other: TSketchModel;
  Host: TWidgetHost;
  Folder: string;
  X, Y, Chair: Integer;

  procedure AddBox(X, Size: Double; IsGroup: Boolean; const Name: string);
  begin
    Model.SelectNone;
    Model.BeginChange;
    Model.DrawPath([Vector3(X, 0, 0), Vector3(X + Size, 0, 0), Vector3(X + Size, Size, 0),
      Vector3(X, Size, 0)], True, False);
    Model.EndChange;
    Model.BeginChange;
    Model.PushPull(0, Size);
    Model.EndChange;
    Model.SelectFace(0, True);
    Model.SelectConnected;
    Modeler.Editor.MakePart(IsGroup, Name);
  end;

  function Names: string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to List.Count - 1 do
      Result := Result + Format('%s %d/%d/%d;', [List.Rows[I].Name, List.Rows[I].Number,
        List.Rows[I].Edges, List.Rows[I].Faces]);
  end;

  procedure CheckNames(const Expected, What: string);
  begin
    Check(Names = Expected, Format('%s: expected "%s", got "%s"', [What, Expected, Names]));
  end;

  procedure SaveRow(const Name: string);
  var
    Png: TPngImage;
    Bitmap: TBitmap;
  begin
    Bitmap := TBitmap.Create;
    Png := TPngImage.Create;
    try
      Other.Clear;
      Other.BeginChange;
      Other.AddModel('One', Model.Whole);
      Other.EndChange;
      Check(Modeler.Editor.TakeSample(Other, Bitmap, 160, 160), 'a small picture');
      Check((Bitmap.Canvas.Pixels[0, 0] = clWhite) and
        (Bitmap.Canvas.Pixels[80, 80] <> clWhite), 'something on white');
      Png.Assign(Bitmap);
      Png.SaveToFile(IncludeTrailingPathDelimiter(ParamStr(1)) + Name + '.png');
    finally
      Png.Free;
      Bitmap.Free;
    end;
  end;

begin
  Modeler.Clear;
  Modeler.HomeView;
  Model := Modeler.Model;
  Other := TSketchModel.Create;
  Folder := GetTempDir + 'parts-' + IntToStr(GetProcessID);
  ForceDirectories(Folder + '/Garden');
  List := TSketchPartList.Create(Form);
  List.Parent := Form;
  List.SetBounds(0, 0, 220, 240);
  List.Modeler := Modeler;
  Check(List.Count = 0, 'no components');
  AddBox(0, 500, False, 'Chair');
  Chair := Model.Places[0].Part;
  Modeler.Editor.MakePart(False, 'Set');
  AddBox(1000, 300, True, 'Group');
  List.UpdateParts;
  CheckNames('Chair 1/12/6;Set 1/12/6;', 'without the group');
  List.Search := 'cha';
  CheckNames('Chair 1/12/6;', 'searched');
  List.Search := '';
  X := Round(Modeler.Camera.ViewWidth / 2);
  Y := Round(Modeler.Camera.ViewHeight * 0.8);

  { A click takes one, and the next one puts it into the drawing. }
  Host := (List.Widget as THeadlessWidget).Host;
  Host.MouseDown(mbLeft, [ssLeft], 80, 10);
  Host.MouseUp(mbLeft, [], 80, 10);
  Check((List.ChosenPart = Chair) and (Modeler.Tool = stPlace), 'it hangs at the mouse');
  List.UpdateParts;
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Host.MouseMove([], X, Y);
  Host.MouseDown(mbLeft, [ssLeft], X, Y);
  Host.MouseUp(mbLeft, [], X, Y);
  Check((Model.NumPlaces = 3) and (Model.Places[2].Part = Chair) and Model.Places[2].Selected,
    'the same component again');
  Check(Model.NumParts = 3, 'and no other one');
  List.UpdateParts;
  CheckNames('Chair 2/12/6;Set 1/12/6;', 'counted');
  Check(List.ChosenPart = Chair, 'still chosen');
  Modeler.Editor.Undo;
  Check(Model.NumPlaces = 2, 'one step');
  Modeler.Editor.Redo;

  { What is selected }
  Model.SelectNone;
  List.SelectChosen;
  Check(not Model.Places[0].Selected and Model.Places[2].Selected, 'all that are here');
  Model.SelectNone;
  Model.SelectPlace(1, True);
  Check(List.ReplaceChosen = 1, 'one was replaced');
  Check((Model.Places[1].Part = Chair) and Model.Places[1].Selected, 'by the chair');
  Modeler.Editor.Undo;
  List.NameChosen('Stool');
  CheckNames('Set 1/12/6;Stool 2/12/6;', 'another name');
  Check(List.ChosenPart = Chair, 'chosen in another row');

  { Files }
  List.SaveChosen(Folder + '/Garden/Bench.ask');
  LoadSketch(Other, Folder + '/Garden/Bench.ask');
  Check((Other.NumFaces = 6) and (Other.NumPlaces = 0) and (Other.NumParts = 0),
    'what is in it, alone');
  List.ChoosePart(Model.Places[0].Part);
  List.SaveChosen(Folder + '/Set.ask');
  LoadSketch(Other, Folder + '/Set.ask');
  Check((Other.NumFaces = 0) and (Other.NumPlaces = 1) and (Other.NumParts = 1),
    'with the component in it');
  with TStringList.Create do
  try
    Text := 'no model';
    SaveToFile(Folder + '/Broken.ask');
    SaveToFile(Folder + '/Notes.txt');
  finally
    Free;
  end;
  List.Source := psFolder;
  List.Folder := Folder;
  Check((List.Count = 3) and (List.Rows[0].Name = 'Broken') and (List.Rows[1].Name = 'Set') and
    (List.Rows[2].Name = 'Bench') and (List.Rows[2].Group = 'Garden'), 'the files');
  List.ChooseFile(Folder + '/Garden/Bench.ask');
  Check((List.ChosenPart < 0) and (List.ItemIndex = 2), 'a file is chosen');
  X := Model.NumPlaces;
  Y := Model.NumParts;
  Check(List.PlaceChosen, 'from a file');
  Host.MouseMove([], 500, 500);
  Host.MouseDown(mbLeft, [ssLeft], 500, 500);
  Host.MouseUp(mbLeft, [], 500, 500);
  Check((Model.NumPlaces = X + 1) and (Model.NumParts = Y + 1), 'a new component');
  Check(Model.Parts[Y].Name = 'Bench', 'called as its file');
  List.UpdateFolder;
  Check(List.PlaceChosen, 'again');
  Host.MouseMove([], 300, 480);
  Host.MouseDown(mbLeft, [ssLeft], 300, 480);
  Host.MouseUp(mbLeft, [], 300, 480);
  Check((Model.NumPlaces = X + 2) and (Model.NumParts = Y + 1), 'is the same component');
  Model.SelectNone;
  Model.SelectPlace(1, True);
  Check((List.ReplaceChosen = 1) and (Model.Places[1].Part = Y), 'a file instead of it');
  List.ItemIndex := 0;
  try
    List.PlaceChosen;
    Check(False, 'a broken file');
  except
    on ESketchError do Check(not Model.Changing, 'nothing happens');
  end;
  if CanDraw then
  begin
    X := 0;
    while List.DrawNext do
      Inc(X);
    Check(X = 3, Format('%d pictures of files', [X]));
    List.Source := psModel;
    X := 0;
    while List.DrawNext do
      Inc(X);
    Check(X = 3, Format('%d pictures', [X]));
    Check(not List.DrawNext, 'they stay');
    SaveRow('sample');
  end;
  { It is not put into itself. }
  List.Source := psModel;
  List.ChoosePart(Model.Places[0].Part);
  Modeler.Editor.SelectPlaces([[0, 0]]);
  Check(Model.NumOpen = 1, 'the set is open');
  Check(not List.PlaceChosen and (List.ReplaceChosen = 0) and not Model.Changing,
    'not into itself');
  List.Free;
  Other.Free;
  DeleteFile(Folder + '/Garden/Bench.ask');
  DeleteFile(Folder + '/Set.ask');
  DeleteFile(Folder + '/Broken.ask');
  DeleteFile(Folder + '/Notes.txt');
  RemoveDir(Folder + '/Garden');
  RemoveDir(Folder);
  Modeler.Clear;
  Modeler.HomeView;
end;

{ Copies for the case of a crash }
procedure TestAutosave;
var
  Documents: TSketchDocuments;
  Keeper, Next: TSketchAutosave;
  Watcher: TWatcher;
  Model: TSketchModel;
  Folder, Name: string;
  Left: TLeftSketches;
  Eye: TVector3;

  procedure AddLine(X: Double);
  begin
    Model.BeginChange;
    Model.DrawPath([Vector3(X, 0, 0), Vector3(X, 1000, 0)], False, False);
    Model.EndChange;
  end;

  { What a program finds that starts now }
  function Found: Integer;
  begin
    Left := Next.Leftovers;
    Result := Length(Left);
  end;

  procedure WriteText(const FileName, Value: string);
  begin
    with TStringList.Create do
    try
      Text := Value;
      SaveToFile(FileName);
    finally
      Free;
    end;
  end;

  { As after a crash: the files are there, but nobody has the lock. }
  procedure Crash;
  var
    Source, Target: string;
    Item: TSearchRec;
    Bytes: TBytesStream;
  begin
    Source := IncludeTrailingPathDelimiter(ExtractFilePath(Name));
    Target := Folder + '/copies/lost/';
    ForceDirectories(Target);
    if FindFirst(Source + '*', faAnyFile and not faDirectory, Item) = 0 then
      repeat
        if Item.Attr and faDirectory <> 0 then Continue;
        Bytes := TBytesStream.Create;
        if Item.Name <> 'lock' then Bytes.LoadFromFile(Source + Item.Name);
        Bytes.SaveToFile(Target + Item.Name);
        Bytes.Free;
      until FindNext(Item) <> 0;
    FindClose(Item);
  end;

  function OwnFile: string;
  var
    Item, Copy: TSearchRec;
  begin
    Result := '';
    if FindFirst(Folder + '/copies/2*', faDirectory, Item) = 0 then
      repeat
        if FindFirst(Folder + '/copies/' + Item.Name + '/*.ask', faAnyFile, Copy) = 0 then
          Result := Folder + '/copies/' + Item.Name + '/' + Copy.Name;
        FindClose(Copy);
      until FindNext(Item) <> 0;
    FindClose(Item);
  end;

begin
  Modeler.Clear;
  Modeler.HomeView;
  Model := Modeler.Model;
  Folder := GetTempDir + 'autosave-' + IntToStr(GetProcessID);
  Watcher := TWatcher.Create;
  Documents := TSketchDocuments.Create(Form);
  Documents.Modeler := Modeler;
  Keeper := TSketchAutosave.Create(Form);
  Keeper.Documents := Documents;
  Keeper.Folder := Folder + '/copies';
  Keeper.OnError := Watcher.Changed;
  Next := TSketchAutosave.Create(Form);
  Next.Folder := Folder + '/copies';
  try
    Check(Keeper.SaveNow and not DirectoryExists(Folder), 'nothing to keep');
    AddLine(0);
    Documents.Current.FileName := '/a/House.ask';
    Documents.Current.IsForeign := True;
    Modeler.Camera.LookAt(Vector3(4000, -3000, 2500), Vector3(500, 500, 500));
    Eye := Modeler.Camera.Eye;
    Check(Keeper.SaveNow, 'a copy');
    Name := OwnFile;
    Check(Name <> '', 'is there');
    Check(Documents.Current.HasChanges, 'the document is not saved by that');
    Check(Found = 0, 'nothing is lost while the program runs');
    DeleteFile(Name);
    Check(Keeper.SaveNow and not FileExists(Name), 'not again without a change');
    AddLine(500);
    Model.BeginChange;
    Check(not Keeper.SaveNow, 'not in a change');
    Model.CancelChange;
    Check(Keeper.SaveNow and FileExists(Name), 'after a change');
    { Two of them, one of which waits }
    Documents.Add;
    AddLine(100);
    Check(Keeper.SaveNow, 'both');
    Crash;
    Check(Found = 2, 'two are lost');
    Check((Left[0].Original = '') and (Left[0].Title = '제목 없음') or
      (Left[1].Original = '') and (Left[1].Title = '제목 없음'), 'one was new');
    if Left[0].Original = '' then Left[0] := Left[1];
    Check((Left[0].Original = '/a/House.ask') and (Left[0].Title = 'House') and
      (Abs(Left[0].Time - Now) < 1 / 24 / 60), 'the other had a file');

    { Saved and closed }
    Documents.Current.MarkSaved;
    Documents.Close(1);
    Documents.Current.MarkSaved;
    Check(Keeper.SaveNow and (OwnFile = ''), 'no copies are needed');

    { Found again }
    Keeper.Recover(Left[0]);
    Check((Documents.Count = 2) and (Documents.Current.FileName = '/a/House.ask') and
      Documents.Current.HasChanges and Documents.Current.IsForeign and (Model.NumEdges = 2),
      'opened as it was');
    Check(Length3(Sub3(Eye, Modeler.Camera.Eye)) < 1e-3, 'seen from the same place');
    Check((Found = 1) and (Left[0].Original = ''), 'the other one is still there');
    Check(OwnFile <> '', 'and what was opened has a copy again');
    Next.Discard(Left[0]);
    Check((Found = 0) and not DirectoryExists(Folder + '/copies/lost'), 'thrown away');
    ForceDirectories(Folder + '/copies/other');
    WriteText(Folder + '/copies/other/mine.ask', 'x');
    Check((Found = 0) and FileExists(Folder + '/copies/other/mine.ask'),
      'what is not ours stays');
    DeleteFile(Folder + '/copies/other/mine.ask');
    RemoveDir(Folder + '/copies/other');
    Keeper.Finish;
    Check(OwnFile = '', 'nothing stays after the end');
    RemoveDir(Folder + '/copies');
    Check(not DirectoryExists(Folder + '/copies'), 'nothing at all');

    { Where nothing can be written }
    WriteText(Folder + '/copies', 'x');
    Watcher.Changes := 0;
    AddLine(900);
    Check(not Keeper.SaveNow and (Watcher.Changes = 1) and (Keeper.Error <> ''), 'told');
    DeleteFile(Folder + '/copies');

    { The file from before }
    Name := Folder + '/plan.ask';
    Check(KeepBackup(Name) and not FileExists(Folder + '/plan~.ask'), 'a new file');
    WriteText(Name, 'one');
    Check(KeepBackup(Name) and FileExists(Folder + '/plan~.ask') and FileExists(Name),
      'the old one');
    WriteText(Name, 'three');
    Check(KeepBackup(Name), 'again');
    with TStringList.Create do
    try
      LoadFromFile(Folder + '/plan~.ask');
      Check(Trim(Text) = 'three', 'the last one');
    finally
      Free;
    end;
    DeleteFile(Name);
    DeleteFile(Folder + '/plan~.ask');
    RemoveDir(Folder);
  finally
    Next.Free;
    Keeper.Free;
    Documents.Free;
    Watcher.Free;
  end;
  Modeler.Clear;
  Modeler.HomeView;
end;

procedure TestHatches;
var
  Lines: TStringList;
  Model: TSketchModel;
  Usual, Mine: TSketchHatches;
  Bitmap, Picture: TBitmap;
  Png: TPngImage;
  Stream: TBytesStream;
  Image: TBytes;
  Style: TSketchStyle;
  Material: TSketchMaterial;
  I, X, Y: Integer;

  { A box of 400 with its lower corner at X, as a group }
  procedure AddBox(X: Double);
  var
    Box: TSketchModel;
  begin
    Box := TSketchModel.Create;
    try
      Box.BeginChange;
      Box.DrawPath([Vector3(X, 0, 0), Vector3(X + 400, 0, 0), Vector3(X + 400, 400, 0),
        Vector3(X, 400, 0)], True, False);
      Box.PushPull(0, 400 * Box.Faces[0].Normal.Z);
      Box.EndChange;
      Model.AddGroup('', Box.Content);
    finally
      Box.Free;
    end;
  end;

  { What is at a place of the plane where it is cut }
  function ColorAt(X, Z: Double): TColor;
  var
    PX, PY: Double;
  begin
    Modeler.Camera.Project(Vector3(X, 200, Z), PX, PY);
    Result := Picture.Canvas.Pixels[Round(PX), Round(PY)];
  end;

begin
  Usual := UsualHatches;
  Check(Length(Usual) = 20, 'the usual hatches');
  Modeler.Clear;
  Model := Modeler.Model;
  Lines := TStringList.Create;
  Bitmap := TBitmap.Create;
  Picture := TBitmap.Create;
  Stream := TBytesStream.Create;
  Png := TPngImage.Create;
  try
    { Red at the upper left, green at the right, white }
    Bitmap.PixelFormat := pf24bit;
    Bitmap.SetSize(40, 20);
    for Y := 0 to 19 do
      for X := 0 to 39 do
        if X >= 20 then
          Bitmap.Canvas.Pixels[X, Y] := clLime
        else if (X < 10) and (Y < 5) then
          Bitmap.Canvas.Pixels[X, Y] := clRed
        else
          Bitmap.Canvas.Pixels[X, Y] := clWhite;
    Png.Assign(Bitmap);
    Png.SaveToStream(Stream);
    Image := Copy(Stream.Bytes, 0, Stream.Size);
    Model.BeginChange;
    for I := 0 to 3 do
      AddBox(I * 508);
    Check(Model.NumPlaces = 4, 'four boxes');
    Mine := [NewHatch('Picture', clWhite)];
    Mine[0].Image := Image;
    Mine[0].ScaleX := 10;
    Mine[0].ScaleY := 10;
    Material := Default(TSketchMaterial);
    Material.Name := 'M';
    Material.Opacity := 1;
    Material.Hatch := Mine;
    Model.PaintPlace(1, Model.AddMaterial(Material));
    Model.HatchPlace(0, [NewHatch('Blue', clBlue)]);
    { Its own one comes before that of the material. }
    Model.PaintPlace(0, 1);
    Model.AddSection(NewSection(Vector3(0, 200, 0), Vector3(0, 1, 0)));
    Model.SelectNone;
    Model.EndChange;
    Style := Model.Style;
    Style.Hatch := [Usual[0]];
    Style.CutColor := clYellow;
    Style.CutLineColor := clBlack;
    Style.Sections := False;
    Model.Style := Style;
    Modeler.Editor.FollowStyle;
    Modeler.Camera.Projection := pkParallel;
    Modeler.Camera.LookAt(Vector3(950, -5000, 200), Vector3(950, 0, 200));
    Modeler.ZoomExtents;
    if not CanDraw then Exit;
    Modeler.Editor.TakePicture(Picture, Modeler.ClientWidth, Modeler.ClientHeight);
    Picture.SaveToFile(ParamStr(1) + '/hatch.bmp');
    Check(ColorAt(200, 200) = clBlue, 'the hatch of a group');
    { The picture begins at the origin, 254 high and wide. }
    Check((ColorAt(508 + 30, 230) = clRed) and (ColorAt(508 + 30, 150) = clWhite) and
      (ColorAt(508 + 200, 100) = clLime) and (ColorAt(508 + 254 + 30, 230) = clRed),
      'the hatch of a material with a picture');
    Check(ColorAt(1016 + 200, 200 + 16) <> clWhite, 'the hatch of the style');
    Style.OnlyHatch := True;
    Model.Style := Style;
    Modeler.Editor.TakePicture(Picture, Modeler.ClientWidth, Modeler.ClientHeight);
    Picture.SaveToFile(ParamStr(1) + '/hatch2.bmp');
    Check(ColorAt(210, 190) <> clBlue, 'only the hatch of the style');
    Style.OnlyHatch := False;
    Model.Style := Style;
    { For itself, and as it is seen }
    Modeler.ExportSection(ParamStr(1) + '/section.pdf', DefaultPage);
    Modeler.ExportSection(ParamStr(1) + '/section.svg', DefaultPage);
    Modeler.Camera.Projection := pkPerspective;
    Modeler.Camera.LookAt(Vector3(-1500, -2500, 1500), Vector3(950, 0, 200));
    Modeler.ExportSection(ParamStr(1) + '/section-seen.svg', DefaultPage, True);
    Modeler.ExportSection(ParamStr(1) + '/section.dxf', DefaultPage);
    Lines.LoadFromFile(ParamStr(1) + '/section.svg');
    Check((Pos('fill="#0000FF"', Lines.Text) > 0) and (Pos('fill="#FFFF00"', Lines.Text) > 0) and
      (Pos('id="CUT"', Lines.Text) > 0) and (Pos('id="HATCH"', Lines.Text) > 0),
      'a section with its colors and hatches');
    Lines.LoadFromFile(ParamStr(1) + '/section.dxf');
    Check((Lines.IndexOf('CUT') > 0) and (Lines.IndexOf('HATCH') > 0), 'a section as DXF');
    Modeler.Clear;
    X := 0;
    try
      Modeler.ExportSection(ParamStr(1) + '/section-none.svg', DefaultPage);
    except
      on ESketchError do Inc(X);
    end;
    Check((X = 1) and not FileExists(ParamStr(1) + '/section-none.svg'), 'nothing is cut');
  finally
    Lines.Free;
    Png.Free;
    Stream.Free;
    Bitmap.Free;
    Picture.Free;
    Modeler.Clear;
    Modeler.HomeView;
  end;
end;

begin
  Application.Initialize;
  CanDraw := StartOffscreenScenes;
  Form := TForm.CreateNew(nil);
  Form.SetBounds(0, 0, 900, 700);
  Modeler := TSketchModeler.Create(Form);
  Modeler.Parent := Form;
  Modeler.SetBounds(0, 0, 800, 600);
  Form.Show;
  TestTools;
  TestSizeLooks;
  TestLabels;
  TestFiles;
  TestImages;
  TestStreaming;
  TestSurfaces;
  TestTexture;
  TestSolids;
  TestSections;
  TestAlong;
  TestLetters;
  TestTerrain;
  TestPicture;
  TestPrint;
  TestSurroundings;
  TestCorners;
  TestEdgeColors;
  TestRecolor;
  TestSeeThrough;
  TestOutlines;
  TestStrokes;
  TestTagList;
  TestTyping;
  TestHolding;
  TestPaintKeys;
  TestPasting;
  TestMoreTools;
  TestCamera;
  TestAxes;
  TestPolygonNumbers;
  TestAlign;
  TestMeeting;
  TestSteps;
  TestTour;
  TestFilm;
  TestTagTool;
  TestHiding;
  TestPhotoMatch;
  TestReport;
  TestTemplates;
  TestDocuments;
  TestPatterns;
  SaveSamples;
  TestHatchList;
  TestOutline;
  TestPartList;
  TestAutosave;
  TestHatches;
  Form.Free;
  WriteLn(Format('Modeler tests: %d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then Halt(1);
end.
