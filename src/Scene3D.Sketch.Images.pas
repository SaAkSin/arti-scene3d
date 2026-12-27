{ Pictures from files: plans to be traced and what covers the faces of a model. }
unit Scene3D.Sketch.Images;

{$mode delphi}{$H+}
{$pointermath on}

interface

uses
  Types, SysUtils, Classes, Math, Vcl.Graphics, Vcl.Imaging.Files, Vcl.Imaging.pngimage,
  Vcl.Imaging.jpeg, Scene3D.Sketch.Model, Scene3D.Sketch.Drawing,
  Scene3D.Light;

{ The pixels of a picture, on white where it is transparent. The caller frees them. }
function DecodeImage(const Data: TBytes): TBitmap;
{ The same for a picture that covers faces, with 32 bits. With HasAlpha the upper ones tell
  how much is there. }
function DecodeTexture(const Data: TBytes; out HasAlpha: Boolean): TBitmap;
{ A picture that goes all around, also one with light in it, as wide as Width, which it is shown
  with. The caller frees it. }
function DecodeAround(const Data: TBytes; Width: Integer): TBitmap;
{ A picture as a drawing that lies on the ground. Its longer side gets this size. }
function ReadPicture(const Data: TBytes; Size: Double): TSketchDrawing;
{ The same when it is known how large the picture is. Scale is how long a pixel is. }
function DrawingOfPicture(const Data: TBytes; Width, Height: Integer;
  Scale: Double): TSketchDrawing;
{ Raises ESketchError, which tells the user why the file cannot be read }
function ReadFile(const FileName: string): TBytes;
{ As .png, .jpg or .bmp. Raises ESketchError when that is not possible. }
procedure WritePicture(Bitmap: TBitmap; const FileName: string);

implementation

var
  { What was read last. A large scan takes seconds to decode, and it is shown next. }
  LastData: TBytes;
  LastBitmap: TBitmap;

function LoadImage(const Data: TBytes): TBitmap;
var
  Graphic: TGraphic;
  Stream: TBytesStream;
begin
  if (Length(Data) > 8) and (Data[0] = $89) and (Data[1] = Ord('P')) then
    Graphic := TPngImage.Create
  else if (Length(Data) > 8) and (Data[0] = $FF) and (Data[1] = $D8) then
    Graphic := TJPEGImage.Create
  else if (Length(Data) > 8) and (Data[0] = Ord('B')) and (Data[1] = Ord('M')) then
    Graphic := TBitmap.Create
  else
    raise ESketchError.Create('PNG, JPG, BMP 그림만 읽을 수 있습니다.');
  Stream := TBytesStream.Create(Data);
  Result := TBitmap.Create;
  try
    try
      Graphic.LoadFromStream(Stream);
      { A bitmap would put a picture of another class on white. }
      if Graphic is TFileGraphic then
        TFileGraphic(Graphic).AssignTo(Result)
      else
        Result.Assign(Graphic);
      if (Result.Width <= 0) or (Result.Height <= 0) then
        raise ESketchError.Create('');
    except
      Result.Free;
      raise ESketchError.Create('그림 파일이 손상되어 읽을 수 없습니다.');
    end;
  finally
    Graphic.Free;
    Stream.Free;
  end;
end;

function DecodeTexture(const Data: TBytes; out HasAlpha: Boolean): TBitmap;
begin
  Result := LoadImage(Data);
  HasAlpha := (Result.PixelFormat = pf32bit) and (Result.AlphaFormat <> afIgnored);
  Result.PixelFormat := pf32bit;
end;

function DecodeImage(const Data: TBytes): TBitmap;
var
  Row: PByte;
  X, Y, I: Integer;
begin
  if (LastBitmap <> nil) and (Data = LastData) then
  begin
    Result := LastBitmap;
    LastBitmap := nil;
    LastData := nil;
    Exit;
  end;
  Result := LoadImage(Data);
  if (Result.PixelFormat <> pf32bit) or (Result.AlphaFormat = afIgnored) then Exit;
  for Y := 0 to Result.Height - 1 do
  begin
    Row := Result.ScanLine[Y];
    for X := 0 to Result.Width - 1 do
    begin
      if Row[3] < 255 then
      begin
        for I := 0 to 2 do
          Row[I] := (Row[I] * Row[3] + 255 * (255 - Row[3])) div 255;
        Row[3] := 255;
      end;
      Inc(Row, 4);
    end;
  end;
end;

function DecodeAround(const Data: TBytes; Width: Integer): TBitmap;
var
  Light: ILightPicture;
  Picture: TBitmap;
  HasAlpha: Boolean;
  X, Y, Height, Level: Integer;
  C: TLightColor;

  { The same as in the shader for what is all around }
  function Shown(const Value: Single): Byte;
  begin
    Result := Round(Power(Value / (1 + Value), 1 / 2.2) * 255);
  end;

begin
  Height := Max(Width div 2, 1);
  Light := nil;
  Picture := nil;
  if TLightPicture.CanRead(Data) then
    try
      Light := TLightPicture.Create(Data);
    except
      on E: ELightError do raise ESketchError.Create(E.Message);
    end
  else
    Picture := DecodeTexture(Data, HasAlpha);
  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(Width, Height);
    if Picture <> nil then
    begin
      Result.Canvas.StretchDraw(Rect(0, 0, Width, Height), Picture);
      Exit;
    end;
    Level := 0;
    while Light.Width shr (Level + 1) >= Width do Inc(Level);
    for Y := 0 to Height - 1 do
      for X := 0 to Width - 1 do
      begin
        C := Light.From(LightWay((X + 0.5) / Width, (Y + 0.5) / Height), Level);
        PLongWord(Result.ScanLine[Y])[X] := $FF000000 or LongWord(Shown(C.R)) shl 16 or
          LongWord(Shown(C.G)) shl 8 or Shown(C.B);
      end;
  finally
    Picture.Free;
  end;
end;

function ReadFile(const FileName: string): TBytes;
var
  Stream: TFileStream;
begin
  Result := nil;
  try
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(Result, Stream.Size);
      if Result <> nil then
        Stream.ReadBuffer(Result[0], Length(Result));
    finally
      Stream.Free;
    end;
  except
    raise ESketchError.CreateFmt('%s 파일을 읽을 수 없습니다.', [FileName]);
  end;
end;

procedure WritePicture(Bitmap: TBitmap; const FileName: string);
var
  Graphic: TGraphic;
  Kind: string;
begin
  Kind := LowerCase(ExtractFileExt(FileName));
  if Kind = '.png' then
    Graphic := TPngImage.Create
  else if (Kind = '.jpg') or (Kind = '.jpeg') then
    Graphic := TJPEGImage.Create
  else if Kind = '.bmp' then
    Graphic := TBitmap.Create
  else
    raise ESketchError.Create('PNG, JPG, BMP 그림으로만 내보낼 수 있습니다.');
  try
    if Graphic is TJPEGImage then TJPEGImage(Graphic).CompressionQuality := 92;
    Graphic.Assign(Bitmap);
    try
      Graphic.SaveToFile(FileName);
    except
      raise ESketchError.CreateFmt('%s 파일을 쓸 수 없습니다.', [FileName]);
    end;
  finally
    Graphic.Free;
  end;
end;

function DrawingOfPicture(const Data: TBytes; Width, Height: Integer;
  Scale: Double): TSketchDrawing;
begin
  Result := Default(TSketchDrawing);
  Result.Image := Data;
  Result.Width := Width;
  Result.Height := Height;
  LayDown(Result, Scale);
end;

function ReadPicture(const Data: TBytes; Size: Double): TSketchDrawing;
var
  Bitmap: TBitmap;
begin
  Bitmap := DecodeImage(Data);
  Result := DrawingOfPicture(Data, Bitmap.Width, Bitmap.Height,
    Size / Max(Bitmap.Width, Bitmap.Height));
  LastBitmap.Free;
  LastBitmap := Bitmap;
  LastData := Data;
end;

finalization
  LastBitmap.Free;
end.
