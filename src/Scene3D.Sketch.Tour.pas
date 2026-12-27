{ Goes from scene to scene in the drawing of a TSketchModeler: to one of them, or through all
  of them one after another. How long that takes is in Model.Tour and in the scenes. }
unit Scene3D.Sketch.Tour;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, Vcl.ExtCtrls, Scene3D.Geometry, Scene3D.View, Scene3D.Sketch.Look,
  Scene3D.Sketch.Model, Scene3D.Sketch.Modeler;

type
  { tsMoving is on the way to a single scene. }
  TTourState = (tsStill, tsMoving, tsPlaying, tsPaused);

  { Without a scene, or when all of them are left out, it does nothing. What the user does to
    the camera ends it. }
  TSketchTour = class(TComponent)
  private
    FModeler: TSketchModeler;
    FTimer: TTimer;
    FState: TTourState;
    FCurrent: Integer;
    { On the way to the current scene, or staying there }
    FOnWay: Boolean;
    { How long that already took, in seconds }
    FDone: Double;
    FFrom, FTo: TSketchCamera;
    { Where this put the camera }
    FLeft: TSketchCamera;
    FLastTick: QWord;
    FOnChange: TNotifyEvent;
    procedure Arrive;
    procedure Go(Index: Integer);
    function GetCurrent: Integer;
    function IsMoved: Boolean;
    procedure Put(const Camera: TSketchCamera);
    procedure SetCurrent(Value: Integer);
    procedure SetModeler(Value: TSketchModeler);
    procedure SetState(Value: TTourState);
    procedure Tick(Sender: TObject);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    { Without Animated the camera is there at once. }
    procedure ShowScene(Index: Integer; Animated: Boolean = True);
    { From the current scene to the next one, and so on. After Pause it goes on. }
    procedure Play;
    procedure Pause;
    { The camera stays where it is. }
    procedure Stop;
    { The same, but a camera on its way goes to the end of it. Call this before the user or
      the program changes something. }
    procedure Finish;
    { The timer calls this while it moves or plays. }
    procedure Advance(Seconds: Double);
    { See TourLength and SceneAt. Nothing moves on its own here. }
    function Duration(Loops: Boolean = False): Double;
    procedure ShowAt(Seconds: Double; Loops: Boolean = False);
    { The scene that was shown last, from 1, or 0. The program sets it when scenes come and
      go. }
    property Current: Integer read GetCurrent write SetCurrent;
    property State: TTourState read FState;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    { There is another scene or another state, or the camera arrived. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ How long it takes to see every scene once, in seconds. With Loops the camera goes back to the
  first one at the end. }
function TourLength(Model: TSketchModel; Loops: Boolean): Double;
{ The scene that one sees after this time, or on the way to it, or 0 without scenes. Camera is
  where the camera is in the beginning, and then. }
function SceneAt(Model: TSketchModel; Seconds: Double; Loops: Boolean;
  var Camera: TSketchCamera): Integer;

implementation

const
  { In milliseconds }
  TickTime = 15;

function SameCamera(const A, B: TSketchCamera): Boolean;

  function Same(const P, Q: TVector3): Boolean;
  begin
    Result := (P.X = Q.X) and (P.Y = Q.Y) and (P.Z = Q.Z);
  end;

begin
  Result := Same(A.Eye, B.Eye) and Same(A.Target, B.Target) and Same(A.Up, B.Up) and
    (A.FieldOfView = B.FieldOfView) and (A.Parallel = B.Parallel);
end;

procedure TSketchTour.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  Stop;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  FCurrent := 0;
  if FModeler <> nil then FModeler.FreeNotification(Self);
end;

procedure TSketchTour.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation <> opRemove) or (AComponent <> FModeler) then Exit;
  FModeler := nil;
  FCurrent := 0;
  SetState(tsStill);
end;

procedure TSketchTour.SetState(Value: TTourState);
var
  IsNew: Boolean;
begin
  IsNew := Value <> FState;
  FState := Value;
  if Value in [tsMoving, tsPlaying] then
  begin
    if FTimer = nil then
    begin
      FTimer := TTimer.Create(Self);
      FTimer.Enabled := False;
      FTimer.Interval := TickTime;
      FTimer.OnTimer := Tick;
    end;
    if not FTimer.Enabled then FLastTick := GetTickCount64;
    FTimer.Enabled := True;
  end
  else if FTimer <> nil then
    FTimer.Enabled := False;
  if IsNew and Assigned(FOnChange) and not (csDestroying in ComponentState) then
    FOnChange(Self);
end;

{ Scenes can be gone in the meantime. }
function TSketchTour.GetCurrent: Integer;
begin
  Result := FCurrent;
  if (FModeler = nil) or (Result > FModeler.Model.NumScenes) then Result := 0;
end;

procedure TSketchTour.SetCurrent(Value: Integer);
begin
  if Value = FCurrent then Exit;
  Stop;
  FCurrent := Value;
end;

{ How long the way to a scene takes }
function MoveTimeOf(Model: TSketchModel; Index: Integer): Double;
begin
  if not Model.Tour.Moves then Exit(0);
  with Model.Scenes[Index].Tour do
    if OwnMove then Exit(MoveTime);
  Result := Model.Tour.MoveTime;
end;

function StayTimeOf(Model: TSketchModel; Index: Integer): Double;
begin
  with Model.Scenes[Index].Tour do
    if OwnStay then Exit(StayTime);
  Result := Model.Tour.StayTime;
end;

{ Zero when there is no other one }
function NextOf(Model: TSketchModel; Index: Integer; Loops: Boolean): Integer;
begin
  for Result := Index + 1 to Model.NumScenes do
    if not Model.Scenes[Result].Tour.Skipped then Exit;
  if Loops then
    for Result := 1 to Index - 1 do
      if not Model.Scenes[Result].Tour.Skipped then Exit;
  Result := 0;
end;

function TourLength(Model: TSketchModel; Loops: Boolean): Double;
var
  I, First: Integer;
begin
  Result := 0;
  First := NextOf(Model, 0, False);
  if First = 0 then Exit;
  Result := StayTimeOf(Model, First);
  I := NextOf(Model, First, False);
  if Loops and (I > 0) then Result := Result + MoveTimeOf(Model, First);
  while I > 0 do
  begin
    Result := Result + MoveTimeOf(Model, I) + StayTimeOf(Model, I);
    I := NextOf(Model, I, False);
  end;
end;

function SceneAt(Model: TSketchModel; Seconds: Double; Loops: Boolean;
  var Camera: TSketchCamera): Integer;
var
  First, Next: Integer;
  Before: TSketchCamera;

  { A scene without a camera has that of the one before. }
  procedure Follow;
  begin
    Before := Camera;
    if spCamera in Model.SceneParts(Result) then
      Camera := Model.Scenes[Result].View.Camera;
  end;

begin
  Result := NextOf(Model, 0, False);
  if Result = 0 then Exit;
  First := Result;
  Follow;
  Seconds := Seconds - StayTimeOf(Model, Result);
  Next := NextOf(Model, Result, Loops);
  while (Seconds > 0) and (Next > 0) do
  begin
    Result := Next;
    Follow;
    if Seconds < MoveTimeOf(Model, Result) then
    begin
      Camera := CameraBetween(Before, Camera, Seconds / MoveTimeOf(Model, Result));
      Exit;
    end;
    { Back at the beginning }
    if Result = First then Exit;
    Seconds := Seconds - MoveTimeOf(Model, Result) - StayTimeOf(Model, Result);
    Next := NextOf(Model, Result, Loops);
  end;
end;

procedure TSketchTour.Put(const Camera: TSketchCamera);
begin
  PutCamera(Camera, FModeler.Camera);
  FLeft := TakeCamera(FModeler.Camera);
  FModeler.CameraChanged;
end;

{ Whether somebody else has moved the camera, or is about to }
function TSketchTour.IsMoved: Boolean;
begin
  Result := (FModeler.Dragging <> snNone) or
    not SameCamera(FLeft, TakeCamera(FModeler.Camera));
end;

{ Shows what belongs to the scene. The camera follows. }
procedure TSketchTour.Go(Index: Integer);
begin
  FCurrent := Index;
  FOnWay := True;
  FDone := 0;
  FModeler.Editor.Cancel;
  FModeler.Model.ShowScene(Index);
  FFrom := TakeCamera(FModeler.Camera);
  FLeft := FFrom;
  FTo := FFrom;
  if spCamera in FModeler.Model.SceneParts(Index) then
    FTo := FModeler.Model.Scenes[Index].View.Camera;
  FModeler.Editor.FollowStyle;
end;

procedure TSketchTour.Arrive;
begin
  FOnWay := False;
  Put(FTo);
end;

procedure TSketchTour.ShowScene(Index: Integer; Animated: Boolean);
begin
  if (FModeler = nil) or (Index < 1) or (Index > FModeler.Model.NumScenes) then Exit;
  FModeler.KeepCamera;
  Go(Index);
  if Animated and (MoveTimeOf(FModeler.Model, Index) > 0) and
    (spCamera in FModeler.Model.SceneParts(Index)) then
  begin
    { It can already be on the way to another one. }
    if FState = tsMoving then FState := tsStill;
    SetState(tsMoving);
    Exit;
  end;
  Arrive;
  FState := tsMoving;
  SetState(tsStill);
end;

procedure TSketchTour.Play;
var
  Next: Integer;
begin
  if (FModeler = nil) or (FState = tsPlaying) then Exit;
  if (FState = tsPaused) and (Current > 0) and not IsMoved then
  begin
    SetState(tsPlaying);
    Exit;
  end;
  Next := NextOf(FModeler.Model, Current, True);
  if Next = 0 then Exit;
  FModeler.KeepCamera;
  Go(Next);
  FState := tsStill;
  SetState(tsPlaying);
end;

procedure TSketchTour.Pause;
begin
  if FState = tsPlaying then SetState(tsPaused);
end;

procedure TSketchTour.Stop;
begin
  SetState(tsStill);
end;

procedure TSketchTour.Finish;
begin
  if FState = tsStill then Exit;
  if FOnWay and (Current > 0) and not IsMoved then Arrive;
  Stop;
end;

procedure TSketchTour.Tick(Sender: TObject);
var
  Now: QWord;
begin
  Now := GetTickCount64;
  Advance((Now - FLastTick) / 1000);
  FLastTick := Now;
end;

procedure TSketchTour.Advance(Seconds: Double);
var
  Time: Double;
  Next: Integer;
begin
  if not (FState in [tsMoving, tsPlaying]) then Exit;
  if (Current = 0) or IsMoved then
  begin
    Stop;
    Exit;
  end;
  FDone := FDone + Seconds;
  if FOnWay then
  begin
    Time := MoveTimeOf(FModeler.Model, FCurrent);
    if FDone < Time then
    begin
      if FState = tsMoving then
        Put(CameraBetween(FFrom, FTo, EasedPart(FDone / Time)))
      else
        Put(CameraBetween(FFrom, FTo, FDone / Time));
      Exit;
    end;
    FDone := FDone - Time;
    Arrive;
    if FState = tsMoving then
      SetState(tsStill)
    else if Assigned(FOnChange) then
      FOnChange(Self);
    { Every scene is there for one picture, however short the times are. }
    Exit;
  end;
  if FDone < StayTimeOf(FModeler.Model, FCurrent) then Exit;
  Time := FDone - StayTimeOf(FModeler.Model, FCurrent);
  Next := NextOf(FModeler.Model, FCurrent, FModeler.Model.Tour.Loops);
  if Next = 0 then
  begin
    Stop;
    Exit;
  end;
  Go(Next);
  FDone := Min(Time, MoveTimeOf(FModeler.Model, Next));
  if FDone > 0 then
    Put(CameraBetween(FFrom, FTo, FDone / MoveTimeOf(FModeler.Model, Next)));
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TSketchTour.Duration(Loops: Boolean): Double;
begin
  Result := 0;
  if FModeler <> nil then Result := TourLength(FModeler.Model, Loops);
end;

procedure TSketchTour.ShowAt(Seconds: Double; Loops: Boolean);
var
  Index: Integer;
  Camera: TSketchCamera;
begin
  if FModeler = nil then Exit;
  Stop;
  Camera := TakeCamera(FModeler.Camera);
  Index := SceneAt(FModeler.Model, Seconds, Loops, Camera);
  if Index = 0 then Exit;
  if Index <> FCurrent then Go(Index);
  FOnWay := False;
  Put(Camera);
end;

end.
