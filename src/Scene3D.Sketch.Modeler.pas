{ A control to build models in space, ready to be put on a form. It is a TSceneView whose left
  button draws: Tool chooses what it does. The program adds the buttons and menus, and shows
  Hint, MeasureName and Measure to the user where it likes. }
unit Scene3D.Sketch.Modeler;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, System.UITypes, Vcl.Graphics, Vcl.Controls, Scene3D.Geometry,
  Scene3D.Painter, Scene3D.View, Scene3D.Sketch.Model, Scene3D.Sketch.Look,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Person, Scene3D.Sketch.Storage,
  Scene3D.Sketch.Export, Scene3D.Sketch.Import, Scene3D.Sketch.Plot, Scene3D.Sketch.PlotFiles,
  Scene3D.Sketch.Images;

type
  { Something that has the mouse in place of the tools as long as it is the Guest of a
    TSketchModeler, such as TSketchPhotoMatch. }
  TSketchGuest = class(TComponent)
  public
    { Over everything else }
    procedure Draw(Painter: TScenePainter); virtual;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); virtual;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); virtual;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); virtual;
    { True when the key was for it }
    function KeyDown(Key: Word; Shift: TShiftState): Boolean; virtual;
    { False keeps the user from turning the camera. }
    function CanTurn: Boolean; virtual;
    procedure CameraMoved; virtual;
    { Another model takes the place of this one. What is not finished yet has to be finished
      or given up. }
    procedure ModelLeaves; virtual;
    { What the user can do next }
    function Hint: string; virtual;
  end;

  TSketchModeler = class(TSceneView)
  private
    FGuest: TSketchGuest;
    FEditor: TSketchEditor;
    FFigure: TPersonFigure;
    FShowFigure: Boolean;
    FOnChange: TNotifyEvent;
    procedure EditorChange(Sender: TObject);
    function GetHint: string;
    function GetMeasure: string;
    function GetMeasureName: string;
    function GetModel: TSketchModel;
    function GetOnAsk: TAskEvent;
    function GetOnWrite: TWriteEvent;
    function GetTool: TSketchTool;
    procedure SetOnAsk(const Value: TAskEvent);
    procedure SetOnWrite(const Value: TWriteEvent);
    procedure SetShowFigure(Value: Boolean);
    procedure ShowNew;
    procedure SetTool(Value: TSketchTool);
    procedure SetGuest(Value: TSketchGuest);
  protected
    function CanTurn: Boolean; override;
    procedure CameraMoved; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DrawBehind(Painter: TScenePainter); override;
    procedure DrawScene(Painter: TScenePainter); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { An empty model. What was there cannot be brought back. }
    procedure Clear;
    { Looks at the origin as in the beginning. Clear leaves the camera where it is. }
    procedure HomeView;
    { Raises ESketchError when the file cannot be read, and leaves the model as it is }
    procedure LoadFromFile(const FileName: string);
    procedure SaveToFile(const FileName: string);
    { Another model instead of this one, which gets a copy of it }
    procedure TakeModel(Source: TSketchModel);
    { Shows the model that waits in Memory, with its camera, and keeps there what was shown.
      TSketchDocuments does this for a program that has several models open. }
    procedure Exchange(Memory: TSketchMemory; Cameras: TSceneCameras);
    { Adds what is in a file to the model as a component: .ask, .obj, .stl, .glb, .gltf and
      .dae. All of these raise ESketchError when the file cannot be read or written. }
    procedure ImportModel(const FileName: string); overload;
    procedure ImportModel(const FileName: string; const Options: TImportOptions); overload;
    { The model for other programs: .obj, .stl, .glb, .dae and .dxf }
    procedure ExportModel(const FileName: string); overload;
    procedure ExportModel(const FileName: string; const Options: TExportOptions); overload;
    { The view as a picture, .png, .jpg or .bmp, without what is selected }
    procedure ExportPicture(const FileName: string; PixelWidth, PixelHeight: Integer);
    { The view as lines, .pdf, .svg or .dxf. Without perspective it has a scale. }
    procedure ExportPlot(const FileName: string; const Page: TPageOptions);
    { Only what the section planes cut through, as the plane is seen from the front, or with
      AsSeen as in the view. Raises ESketchError when nothing is cut. }
    procedure ExportSection(const FileName: string; const Page: TPageOptions;
      AsSeen: Boolean = False);
    { Shows again what the model says about its style, and how large it is. After changes that
      the program makes with Editor or with BeginStep and EndStep this is not needed. }
    procedure ModelChanged;
    { Everything that the user can do, for menus and buttons }
    property Editor: TSketchEditor read FEditor;
    { Who has the mouse, or nil. The tools go on where they were afterwards. }
    property Guest: TSketchGuest read FGuest write SetGuest;
    { What was drawn. Changes by the program go between Editor.BeginStep and EndStep. }
    property Model: TSketchModel read GetModel;
    { What the user can do next, and the measurement that belongs to it }
    property ToolHint: string read GetHint;
    property MeasureName: string read GetMeasureName;
    property Measure: string read GetMeasure;
  published
    { A person, 1.7 m tall, who shows how large things are }
    property ShowFigure: Boolean read FShowFigure write SetShowFigure default True;
    { Navigation comes first. With snNone the left button is for the tool. }
    property Tool: TSketchTool read GetTool write SetTool default stSelect;
    { Before the whole model gets another size. Without it nobody is asked. }
    property OnAsk: TAskEvent read GetOnAsk write SetOnAsk;
    { For the text of a label. Without it a label says what it points at. }
    property OnWrite: TWriteEvent read GetOnWrite write SetOnWrite;
    { After everything that changes the model, the hint or the measurement }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

{ TSketchGuest }

procedure TSketchGuest.Draw(Painter: TScenePainter);
begin
end;

procedure TSketchGuest.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
end;

procedure TSketchGuest.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
end;

procedure TSketchGuest.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
end;

function TSketchGuest.KeyDown(Key: Word; Shift: TShiftState): Boolean;
begin
  Result := False;
end;

function TSketchGuest.CanTurn: Boolean;
begin
  Result := True;
end;

procedure TSketchGuest.ModelLeaves;
begin
end;

procedure TSketchGuest.CameraMoved;
begin
end;

function TSketchGuest.Hint: string;
begin
  Result := '';
end;

{ TSketchModeler }

constructor TSketchModeler.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowFigure := True;
  FFigure := TPersonFigure.Create(Vector3(-900, 0, 0));
  FEditor := TSketchEditor.Create(Self);
  FEditor.Show.Figure := FFigure;
  FEditor.OnChange := EditorChange;
  HomeView;
  ForgetCameras;
  ModelChanged;
end;

destructor TSketchModeler.Destroy;
begin
  if FEditor <> nil then
    FEditor.OnChange := nil;
  FreeAndNil(FEditor);
  FreeAndNil(FFigure);
  inherited Destroy;
end;

procedure TSketchModeler.SetGuest(Value: TSketchGuest);
begin
  if Value = FGuest then Exit;
  FEditor.Cancel;
  if FGuest <> nil then FGuest.RemoveFreeNotification(Self);
  FGuest := Value;
  if FGuest <> nil then FGuest.FreeNotification(Self);
  EditorChange(Self);
end;

procedure TSketchModeler.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FGuest) then FGuest := nil;
end;

function TSketchModeler.CanTurn: Boolean;
begin
  Result := (FGuest = nil) or FGuest.CanTurn;
end;

procedure TSketchModeler.CameraMoved;
begin
  inherited CameraMoved;
  if FGuest <> nil then FGuest.CameraMoved;
end;

function TSketchModeler.GetHint: string;
begin
  if FGuest <> nil then Exit(FGuest.Hint);
  Result := FEditor.Hint;
end;

function TSketchModeler.GetMeasure: string;
begin
  Result := FEditor.Measure;
end;

function TSketchModeler.GetMeasureName: string;
begin
  Result := FEditor.MeasureName;
end;

function TSketchModeler.GetModel: TSketchModel;
begin
  Result := FEditor.Model;
end;

function TSketchModeler.GetOnAsk: TAskEvent;
begin
  Result := FEditor.OnAsk;
end;

function TSketchModeler.GetOnWrite: TWriteEvent;
begin
  Result := FEditor.OnWrite;
end;

procedure TSketchModeler.SetOnWrite(const Value: TWriteEvent);
begin
  FEditor.OnWrite := Value;
end;

procedure TSketchModeler.SetOnAsk(const Value: TAskEvent);
begin
  FEditor.OnAsk := Value;
end;

function TSketchModeler.GetTool: TSketchTool;
begin
  Result := FEditor.Tool;
end;

procedure TSketchModeler.SetTool(Value: TSketchTool);
begin
  FEditor.Tool := Value;
end;

procedure TSketchModeler.SetShowFigure(Value: Boolean);
begin
  if FShowFigure = Value then Exit;
  FShowFigure := Value;
  FEditor.Show.Figure := nil;
  if Value then
    FEditor.Show.Figure := FFigure;
  ModelChanged;
end;

procedure TSketchModeler.ModelChanged;
begin
  SetUpView(Self, Model, FEditor.Show.Figure);
  Invalidate;
end;

procedure TSketchModeler.EditorChange(Sender: TObject);
begin
  ModelChanged;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSketchModeler.Clear;
begin
  FEditor.Cancel;
  Model.Clear;
  FEditor.Restart;
  FEditor.FollowStyle;
  ForgetCameras;
end;

procedure TSketchModeler.HomeView;
begin
  KeepCamera;
  Camera.FieldOfView := 35;
  Camera.Projection := pkPerspective;
  { The red axis goes to the lower right, and the green one to the upper right. }
  Camera.LookAt(Vector3(3600, -7000, 2600), Vector3(200, 0, 1100));
  Camera.Ratio := 0;
  CameraChanged;
end;

procedure TSketchModeler.LoadFromFile(const FileName: string);
begin
  FEditor.Cancel;
  LoadSketch(Model, FileName);
  ShowNew;
end;

procedure TSketchModeler.TakeModel(Source: TSketchModel);
begin
  FEditor.Cancel;
  Model.Assign(Source.Whole);
  ShowNew;
end;

procedure TSketchModeler.Exchange(Memory: TSketchMemory; Cameras: TSceneCameras);
begin
  if FGuest <> nil then FGuest.ModelLeaves;
  FEditor.Cancel;
  Model.Exchange(Memory);
  ExchangeCameras(Cameras);
  FEditor.Restart;
  FEditor.FollowStyle;
end;

{ After another model has come }
procedure TSketchModeler.ShowNew;
begin
  FEditor.Restart;
  FEditor.FollowStyle;
  if Model.Camera.Known then
  begin
    PutCamera(Model.Camera, Camera);
    CameraChanged;
  end
  else
    ZoomExtents;
  { They are of another model. }
  ForgetCameras;
end;

procedure TSketchModeler.SaveToFile(const FileName: string);
begin
  FEditor.Cancel;
  Model.SetCamera(TakeCamera(Camera));
  SaveSketch(Model, FileName);
end;

procedure TSketchModeler.ImportModel(const FileName: string);
begin
  ImportModel(FileName, DefaultImport);
end;

procedure TSketchModeler.ImportModel(const FileName: string; const Options: TImportOptions);
var
  Other: TSketchModel;
  State: TSketchState;
begin
  if SameText(ExtractFileExt(FileName), '.ask') then
  begin
    Other := TSketchModel.Create;
    try
      LoadSketch(Other, FileName);
      State := Other.Whole;
    finally
      Other.Free;
    end;
  end
  else
    State := ReadModel(FileName, Options);
  FEditor.AddModel(ChangeFileExt(ExtractFileName(FileName), ''), State);
  ZoomExtents;
end;

procedure TSketchModeler.ExportModel(const FileName: string);
begin
  ExportModel(FileName, DefaultExport(FileName));
end;

procedure TSketchModeler.ExportModel(const FileName: string; const Options: TExportOptions);
begin
  FEditor.Cancel;
  Scene3D.Sketch.Export.ExportModel(Model, FileName, Options);
end;

procedure TSketchModeler.ExportPicture(const FileName: string; PixelWidth,
  PixelHeight: Integer);
var
  Bitmap: TBitmap;
begin
  FEditor.Cancel;
  Bitmap := TBitmap.Create;
  try
    if not FEditor.TakePicture(Bitmap, PixelWidth, PixelHeight) then
      raise ESketchError.Create('이 크기의 그림을 만들 수 없습니다.');
    WritePicture(Bitmap, FileName);
  finally
    Bitmap.Free;
  end;
end;

procedure TSketchModeler.ExportPlot(const FileName: string; const Page: TPageOptions);
var
  Mine: TPageOptions;
begin
  FEditor.Cancel;
  Camera.SetViewSize(ClientWidth, ClientHeight);
  Mine := Page;
  SavePlot(PlotForPage(Model, Camera, Mine), FileName, Mine);
end;

procedure TSketchModeler.ExportSection(const FileName: string; const Page: TPageOptions;
  AsSeen: Boolean);
var
  Mine: TPageOptions;
begin
  FEditor.Cancel;
  Camera.SetViewSize(ClientWidth, ClientHeight);
  Mine := Page;
  SavePlot(SectionForPage(Model, Camera, AsSeen, Mine), FileName, Mine);
end;

procedure TSketchModeler.DrawBehind(Painter: TScenePainter);
begin
  FEditor.DrawBehind(Painter);
  inherited DrawBehind(Painter);
end;

procedure TSketchModeler.DrawScene(Painter: TScenePainter);
var
  Shown: TSketchModel;
  IsHidden: Boolean;
begin
  FEditor.Prepare;
  FEditor.PictureShow.BeginFog(Painter);
  Shown := FEditor.PictureModel;
  IsHidden := (Shown = nil) and FEditor.HidesModel;
  if Shown = nil then Shown := Model;
  if FShowFigure and not Shown.NoFigure and not IsHidden then
  begin
    FEditor.PictureShow.BeginCut(Painter);
    FFigure.Draw(Painter);
    FEditor.PictureShow.EndCut(Painter);
  end;
  FEditor.Draw(Painter);
  if FGuest <> nil then FGuest.Draw(Painter);
  inherited DrawScene(Painter);
end;

{ The events of the control come first, so that the program can take the key away. }
procedure TSketchModeler.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if FGuest <> nil then
  begin
    if FGuest.KeyDown(Key, Shift) then Key := 0;
    Exit;
  end;
  if (Key <> 0) and (Shift * [ssCtrl, ssCommand] = []) and FEditor.KeyDown(Key, Shift) then
    Key := 0;
end;

procedure TSketchModeler.KeyPress(var Key: Char);
begin
  inherited KeyPress(Key);
  if (Key <> #0) and (FGuest = nil) and FEditor.KeyPress(Key) then
    Key := #0;
end;

procedure TSketchModeler.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if FGuest <> nil then
    FGuest.MouseDown(Button, Shift, X, Y)
  else
    FEditor.MouseDown(Button, Shift, X, Y);
end;

procedure TSketchModeler.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FGuest <> nil then
    FGuest.MouseMove(Shift, X, Y)
  else
    FEditor.MouseMove(Shift, X, Y);
end;

procedure TSketchModeler.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FGuest <> nil then
    FGuest.MouseUp(Button, Shift, X, Y)
  else
    FEditor.MouseUp(Button, Shift, X, Y);
end;

end.
