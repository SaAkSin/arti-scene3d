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
    function MoveTimeOf(Index: Integer): Double;
    function NextOf(Index: Integer; Loops: Boolean): Integer;
    procedure Put(const Camera: TSketchCamera);
    procedure SetCurrent(Value: Integer);
    procedure SetModeler(Value: TSketchModeler);
    procedure SetState(Value: TTourState);
    function StayTimeOf(Index: Integer): Double;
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
    { How long it takes to see every scene once, in seconds, and what one sees at a time in
      this. For films: nothing moves on its own here. }
    function Duration: Double;
    procedure ShowAt(Seconds: Double);
    { The scene that was shown last, from 1, or 0. The program sets it when scenes come and
      go. }
    property Current: Integer read GetCurrent write SetCurrent;
    property State: TTourState read FState;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    { There is another scene or another state, or the camera arrived. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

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

function TSketchTour.MoveTimeOf(Index: Integer): Double;
begin
  if not FModeler.Model.Tour.Moves then Exit(0);
  with FModeler.Model.Scenes[Index].Tour do
    if OwnMove then Exit(MoveTime);
  Result := FModeler.Model.Tour.MoveTime;
end;

function TSketchTour.StayTimeOf(Index: Integer): Double;
begin
  with FModeler.Model.Scenes[Index].Tour do
    if OwnStay then Exit(StayTime);
  Result := FModeler.Model.Tour.StayTime;
end;

{ Zero when there is no other one }
function TSketchTour.NextOf(Index: Integer; Loops: Boolean): Integer;
begin
  for Result := Index + 1 to FModeler.Model.NumScenes do
    if not FModeler.Model.Scenes[Result].Tour.Skipped then Exit;
  if Loops then
    for Result := 1 to Index - 1 do
      if not FModeler.Model.Scenes[Result].Tour.Skipped then Exit;
  Result := 0;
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
  if Animated and (MoveTimeOf(Index) > 0) and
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
  Next := NextOf(Current, True);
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
    Time := MoveTimeOf(FCurrent);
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
  if FDone < StayTimeOf(FCurrent) then Exit;
  Time := FDone - StayTimeOf(FCurrent);
  Next := NextOf(FCurrent, FModeler.Model.Tour.Loops);
  if Next = 0 then
  begin
    Stop;
    Exit;
  end;
  Go(Next);
  FDone := Min(Time, MoveTimeOf(Next));
  if FDone > 0 then
    Put(CameraBetween(FFrom, FTo, FDone / MoveTimeOf(Next)));
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TSketchTour.Duration: Double;
var
  I: Integer;
begin
  Result := 0;
  if FModeler = nil then Exit;
  I := NextOf(0, False);
  if I = 0 then Exit;
  Result := StayTimeOf(I);
  I := NextOf(I, False);
  while I > 0 do
  begin
    Result := Result + MoveTimeOf(I) + StayTimeOf(I);
    I := NextOf(I, False);
  end;
end;

procedure TSketchTour.ShowAt(Seconds: Double);
var
  Index, Next: Integer;
  Before, Camera: TSketchCamera;
  Part: Double;

  { A scene without a camera has that of the one before. }
  procedure Follow;
  begin
    Before := Camera;
    if spCamera in FModeler.Model.SceneParts(Index) then
      Camera := FModeler.Model.Scenes[Index].View.Camera;
  end;

begin
  if FModeler = nil then Exit;
  Stop;
  Index := NextOf(0, False);
  if Index = 0 then Exit;
  Camera := TakeCamera(FModeler.Camera);
  Follow;
  Part := 1;
  Seconds := Seconds - StayTimeOf(Index);
  Next := NextOf(Index, False);
  while (Seconds > 0) and (Next > 0) do
  begin
    Index := Next;
    Follow;
    if Seconds < MoveTimeOf(Index) then
    begin
      Part := Seconds / MoveTimeOf(Index);
      Break;
    end;
    Seconds := Seconds - MoveTimeOf(Index) - StayTimeOf(Index);
    Next := NextOf(Index, False);
  end;
  if Index <> FCurrent then Go(Index);
  FOnWay := False;
  Put(CameraBetween(Before, Camera, Part));
end;

end.
