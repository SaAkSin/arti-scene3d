{ Goes through the scenes of a TSketchModeler and writes what one sees as a film. How long each
  scene stays and how long the way to the next one takes is in Model.Tour and in the scenes. }
unit Scene3D.Sketch.Film;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, Vcl.Graphics, Scene3D.Sketch.Look, Scene3D.Sketch.Model,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Modeler, Scene3D.Sketch.Tour, Scene3D.Sketch.FilmFiles;

type
  { After each picture. Without Goes it ends, and there is no file. }
  TFilmProgress = procedure(Sender: TObject; Done, Total: Integer;
    var Goes: Boolean) of object;

  { The model and the view stay as they are. }
  TSketchFilm = class(TComponent)
  private
    FModeler: TSketchModeler;
    FPixelWidth, FPixelHeight, FRate: Integer;
    FLineScale: Double;
    FLoopsBack: Boolean;
    FOnProgress: TFilmProgress;
    function HasLineScale: Boolean;
    procedure SetModeler(Value: TSketchModeler);
    procedure SetPixelHeight(Value: Integer);
    procedure SetPixelWidth(Value: Integer);
    procedure SetRate(Value: Integer);
    procedure SetLineScale(const Value: Double);
    function TakeAt(Bitmap: TBitmap; Seconds: Double; Width, Height: Integer;
      const Scale: Double): Boolean;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    { In seconds, or 0 when there is nothing to go to }
    function Duration: Double;
    { How many pictures it has }
    function PictureCount: Integer;
    { As .mp4 on a Mac, as .avi, or as numbered pictures, .png or .jpg. False when OnProgress
      ended it. Raises ESketchError when it cannot be made. }
    function SaveToFile(const FileName: string): Boolean;
    { What one sees after this time, as large as the film }
    procedure TakePicture(Bitmap: TBitmap; Seconds: Double);
    { The same as small as this, to look at before the film is made. False without a picture }
    function TakePreview(Bitmap: TBitmap; Seconds: Double; MostWidth, MostHeight: Integer): Boolean;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    { Even numbers for .mp4 }
    property PixelWidth: Integer read FPixelWidth write SetPixelWidth default 1280;
    property PixelHeight: Integer read FPixelHeight write SetPixelHeight default 720;
    { In pictures for each second }
    property Rate: Integer read FRate write SetRate default 24;
    { How thick lines are and how large letters, compared with the view }
    property LineScale: Double read FLineScale write SetLineScale stored HasLineScale;
    { From the last scene back to the first one }
    property LoopsBack: Boolean read FLoopsBack write FLoopsBack default True;
    property OnProgress: TFilmProgress read FOnProgress write FOnProgress;
  end;

const
  { SketchUp takes these, too. }
  MostFilmRate = 60;
  LeastFilmWidth = 320;
  LeastFilmHeight = 180;
  MostFilmWidth = 4096;
  MostFilmHeight = 2304;

implementation

constructor TSketchFilm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPixelWidth := 1280;
  FPixelHeight := 720;
  FRate := 24;
  FLineScale := 1;
  FLoopsBack := True;
end;

procedure TSketchFilm.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  if FModeler <> nil then FModeler.FreeNotification(Self);
end;

procedure TSketchFilm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then FModeler := nil;
end;

procedure TSketchFilm.SetPixelWidth(Value: Integer);
begin
  FPixelWidth := EnsureRange(Value, LeastFilmWidth, MostFilmWidth);
end;

procedure TSketchFilm.SetPixelHeight(Value: Integer);
begin
  FPixelHeight := EnsureRange(Value, LeastFilmHeight, MostFilmHeight);
end;

procedure TSketchFilm.SetRate(Value: Integer);
begin
  FRate := EnsureRange(Value, 1, MostFilmRate);
end;

procedure TSketchFilm.SetLineScale(const Value: Double);
begin
  FLineScale := EnsureRange(Value, 0.25, 100);
end;

function TSketchFilm.HasLineScale: Boolean;
begin
  Result := FLineScale <> 1;
end;

function TSketchFilm.Duration: Double;
begin
  Result := 0;
  if FModeler <> nil then Result := TourLength(FModeler.Model, FLoopsBack);
end;

function TSketchFilm.PictureCount: Integer;
begin
  Result := 0;
  if Duration > 0 then Result := Max(1, Round(Duration * FRate));
end;

{ Shows this moment in what the editor takes pictures of }
procedure ShowMoment(Modeler: TSketchModeler; Seconds: Double; Loops: Boolean;
  const Start: TSketchCamera; var Shown: Integer);
var
  Camera: TSketchCamera;
  Index: Integer;
  Model: TSketchModel;
begin
  Model := Modeler.Editor.PictureModel;
  Camera := Start;
  Index := SceneAt(Model, Seconds, Loops, Camera);
  if (Index > 0) and (Index <> Shown) then Model.ShowScene(Index);
  Shown := Index;
  PutCamera(Camera, Modeler.Camera);
end;

procedure TSketchFilm.TakePicture(Bitmap: TBitmap; Seconds: Double);
begin
  TakeAt(Bitmap, Seconds, FPixelWidth, FPixelHeight, FLineScale);
end;

function TSketchFilm.TakePreview(Bitmap: TBitmap; Seconds: Double;
  MostWidth, MostHeight: Integer): Boolean;
var
  Part: Double;
begin
  Part := Min(1, Min(MostWidth / FPixelWidth, MostHeight / FPixelHeight));
  Result := TakeAt(Bitmap, Seconds, Max(1, Round(FPixelWidth * Part)),
    Max(1, Round(FPixelHeight * Part)), FLineScale * Part);
end;

function TSketchFilm.TakeAt(Bitmap: TBitmap; Seconds: Double; Width, Height: Integer;
  const Scale: Double): Boolean;
var
  Start: TSketchCamera;
  Shown: Integer;
begin
  Result := False;
  if FModeler = nil then Exit;
  Start := TakeCamera(FModeler.Camera);
  Shown := 0;
  FModeler.Editor.BeginPictures;
  try
    ShowMoment(FModeler, Seconds, FLoopsBack, Start, Shown);
    Result := FModeler.Editor.TakePicture(Bitmap, Width, Height, Scale);
  finally
    FModeler.Editor.EndPictures;
    PutCamera(Start, FModeler.Camera);
    FModeler.Invalidate;
  end;
end;

function TSketchFilm.SaveToFile(const FileName: string): Boolean;
var
  Kind: TFilmFileClass;
  Film: TFilmFile;
  Bitmap: TBitmap;
  Start: TSketchCamera;
  I, Total, Shown: Integer;
begin
  Total := PictureCount;
  if Total = 0 then
    raise ESketchError.Create('애니메이션의 길이가 0초입니다. 장면과 시간을 먼저 정하세요.');
  Kind := FilmFileFor(FileName);
  if Kind = nil then
    raise ESketchError.CreateFmt('애니메이션을 %s 파일로는 만들 수 없습니다.',
      [ExtractFileExt(FileName)]);
  Result := True;
  FModeler.Editor.Cancel;
  Start := TakeCamera(FModeler.Camera);
  Shown := 0;
  Bitmap := TBitmap.Create;
  Film := nil;
  FModeler.Editor.BeginPictures;
  try
    Film := Kind.Create(FileName, FPixelWidth, FPixelHeight, FRate);
    for I := 0 to Total - 1 do
    begin
      ShowMoment(FModeler, I / FRate, FLoopsBack, Start, Shown);
      if not FModeler.Editor.TakePicture(Bitmap, FPixelWidth, FPixelHeight, FLineScale) then
        raise ESketchError.Create('이 크기의 그림을 만들 수 없습니다.');
      Film.Add(Bitmap);
      if Assigned(FOnProgress) then FOnProgress(Self, I + 1, Total, Result);
      if not Result then Break;
    end;
    if Result then Film.Finish;
  finally
    FModeler.Editor.EndPictures;
    PutCamera(Start, FModeler.Camera);
    FModeler.Invalidate;
    Film.Free;
    Bitmap.Free;
  end;
end;

end.
