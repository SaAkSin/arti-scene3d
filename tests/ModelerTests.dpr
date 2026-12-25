{ Tests of the control that builds models, as a program uses it that has nothing but a form.
  Build with VCL_HEADLESS defined; see tests/run.sh.
  Usage: ModelerTests <directory for pictures> }
program ModelerTests;

uses
  {$ifdef UNIX}cwstring, {$endif} Types, SysUtils, Classes, Math, System.UITypes, Vcl.Backend,
  Vcl.Backend.Headless, Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Imaging.pngimage,
  Scene3D.Geometry, Scene3D.Painter, Scene3D.View, Scene3D.Sketch.Model,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Solid, Scene3D.Sketch.Images, Scene3D.Sketch.Modeler, OffscreenScene;

type
  TWatcher = class
    Changes: Integer;
    procedure Changed(Sender: TObject);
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

procedure ClickAt(X, Y, Z: Double);
var
  PX, PY: Double;
  Host: TWidgetHost;
begin
  Check(Modeler.Camera.Project(Vector3(X, Y, Z), PX, PY), 'a point is in front');
  Host := (Modeler.Widget as THeadlessWidget).Host;
  Host.MouseMove([], Round(PX), Round(PY));
  Host.MouseDown(mbLeft, [ssLeft], Round(PX), Round(PY));
  Host.MouseUp(mbLeft, [], Round(PX), Round(PY));
  { Two of them are no double click. }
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
    Modeler.Navigation := snNone;
  finally
    Modeler.OnChange := nil;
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
  TestFiles;
  TestImages;
  TestStreaming;
  TestSurfaces;
  TestSolids;
  Form.Free;
  WriteLn(Format('Modeler tests: %d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then Halt(1);
end.
