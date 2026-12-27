{ Writes pictures one after the other as a film: .mp4 with H.264, which only macOS makes, .avi
  with every picture as a JPEG, or as numbered pictures. }
unit Scene3D.Sketch.FilmFiles;

{$mode delphi}{$H+}
{$pointermath on}

interface

uses
  SysUtils, Classes, Math, Vcl.Graphics, Vcl.Imaging.jpeg, Scene3D.Sketch.Model,
  Scene3D.Sketch.Images;

type
  { The file is there after Finish. When it is freed before, nothing is left of it, and a file
    that was there with this name is still the old one. All of these raise ESketchError. }
  TFilmFile = class
  private
    FFileName, FWorkName: string;
    FWidth, FHeight, FRate, FCount: Integer;
    FFinished: Boolean;
  protected
    procedure Write(Bitmap: TBitmap); virtual; abstract;
    procedure Close; virtual;
    { Nothing of it may be left. }
    procedure Drop; virtual;
    property WorkName: string read FWorkName;
  public
    constructor Create(const FileName: string; Width, Height, Rate: Integer); virtual;
    destructor Destroy; override;
    { The next picture, which has to be as large as the film }
    procedure Add(Bitmap: TBitmap);
    procedure Finish;
    { How many pictures there are }
    property Count: Integer read FCount;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    { In pictures for each second }
    property Rate: Integer read FRate;
  end;
  TFilmFileClass = class of TFilmFile;

{ By the ending of the name. Nil when it cannot be made here. }
function FilmFileFor(const FileName: string): TFilmFileClass;
{ Such as .mp4, the best one first }
function FilmEndings: TArray<string>;
{ The name of one of the pictures when the film is numbered pictures }
function NumberedName(const FileName: string; Number: Integer): string;

implementation

{$ifdef DARWIN}
uses
  dynlibs;
{$endif}

const
  CannotWrite = '%s 파일을 쓸 수 없습니다.';

{ TFilmFile }

constructor TFilmFile.Create(const FileName: string; Width, Height, Rate: Integer);
begin
  inherited Create;
  if (Width < 2) or (Height < 2) or (Rate < 1) then
    raise ESketchError.Create('이 크기의 애니메이션을 만들 수 없습니다.');
  FFileName := FileName;
  FWorkName := ChangeFileExt(FileName, '') + '.part' + ExtractFileExt(FileName);
  FWidth := Width;
  FHeight := Height;
  FRate := Rate;
end;

destructor TFilmFile.Destroy;
begin
  if not FFinished and (FWorkName <> '') then Drop;
  inherited Destroy;
end;

procedure TFilmFile.Close;
begin
end;

procedure TFilmFile.Drop;
begin
  if FileExists(FWorkName) then DeleteFile(FWorkName);
end;

procedure TFilmFile.Add(Bitmap: TBitmap);
begin
  if (Bitmap.Width <> FWidth) or (Bitmap.Height <> FHeight) then
    raise ESketchError.Create('그림의 크기가 애니메이션과 다릅니다.');
  Write(Bitmap);
  Inc(FCount);
end;

procedure TFilmFile.Finish;
begin
  if FFinished then Exit;
  Close;
  if FileExists(FWorkName) then
  begin
    if FileExists(FFileName) then DeleteFile(FFileName);
    if not RenameFile(FWorkName, FFileName) then
      raise ESketchError.CreateFmt(CannotWrite, [FFileName]);
  end;
  FFinished := True;
end;

{ Numbered pictures }

type
  TPictureFiles = class(TFilmFile)
  protected
    procedure Write(Bitmap: TBitmap); override;
    procedure Drop; override;
  end;

function NumberedName(const FileName: string; Number: Integer): string;
begin
  Result := Format('%s%.4d%s', [ChangeFileExt(FileName, ''), Number, ExtractFileExt(FileName)]);
end;

procedure TPictureFiles.Write(Bitmap: TBitmap);
begin
  WritePicture(Bitmap, NumberedName(FFileName, Count + 1));
end;

procedure TPictureFiles.Drop;
var
  I: Integer;
begin
  for I := 1 to Count do DeleteFile(NumberedName(FFileName, I));
end;

{ AVI }

type
  TAviFile = class(TFilmFile)
  private
    FStream: TFileStream;
    FPicture: TJPEGImage;
    FIndex: array of record
      Place, Size: LongWord;
    end;
    { Where the pictures begin, for the index }
    FMovie: Int64;
    FLargest: LongWord;
    procedure Header;
    procedure Letters(const Text: AnsiString);
    procedure Number(Value: LongWord);
    procedure Short(Value: Word);
  protected
    procedure Write(Bitmap: TBitmap); override;
    procedure Close; override;
    procedure Drop; override;
  public
    constructor Create(const FileName: string; Width, Height, Rate: Integer); override;
    destructor Destroy; override;
  end;

const
  { Some programs do not read more. }
  MostAvi = $7F000000;
  HasIndex = $10;
  IsKeyPicture = $10;
  { Of the list with the header, without the first eight bytes of it }
  HeaderList = 4 + 8 + 56 + 8 + 4 + 8 + 56 + 8 + 40;

constructor TAviFile.Create(const FileName: string; Width, Height, Rate: Integer);
begin
  inherited Create(FileName, Width, Height, Rate);
  FPicture := TJPEGImage.Create;
  FPicture.CompressionQuality := 92;
  try
    FStream := TFileStream.Create(WorkName, fmCreate);
    Header;
  except
    raise ESketchError.CreateFmt(CannotWrite, [FileName]);
  end;
end;

destructor TAviFile.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

procedure TAviFile.Drop;
begin
  FreeAndNil(FStream);
  inherited Drop;
end;

procedure TAviFile.Letters(const Text: AnsiString);
begin
  FStream.WriteBuffer(Text[1], Length(Text));
end;

procedure TAviFile.Number(Value: LongWord);
begin
  Value := NtoLE(Value);
  FStream.WriteBuffer(Value, 4);
end;

procedure TAviFile.Short(Value: Word);
begin
  Value := NtoLE(Value);
  FStream.WriteBuffer(Value, 2);
end;

{ Written once more at the end, when everything in it is known }
procedure TAviFile.Header;
var
  I: Integer;
begin
  FStream.Position := 0;
  Letters('RIFF');
  Number(Max(0, FStream.Size - 8));
  Letters('AVI LIST');
  Number(HeaderList);
  Letters('hdrlavih');
  Number(56);
  Number(Round(1000000 / Rate));
  Number(FLargest * LongWord(Rate));
  Number(0);
  Number(HasIndex);
  Number(Count);
  Number(0);
  Number(1);
  Number(FLargest);
  Number(Width);
  Number(Height);
  for I := 1 to 4 do Number(0);
  Letters('LIST');
  Number(4 + 8 + 56 + 8 + 40);
  Letters('strlstrh');
  Number(56);
  Letters('vidsMJPG');
  for I := 1 to 3 do Number(0);
  Number(1);
  Number(Rate);
  Number(0);
  Number(Count);
  Number(FLargest);
  { The quality is not said. }
  Number($FFFFFFFF);
  Number(0);
  Short(0);
  Short(0);
  Short(Width);
  Short(Height);
  Letters('strf');
  Number(40);
  Number(40);
  Number(Width);
  Number(Height);
  Short(1);
  Short(24);
  Letters('MJPG');
  Number(Width * Height * 3);
  for I := 1 to 4 do Number(0);
  Letters('LIST');
  if FMovie = 0 then
  begin
    Number(0);
    FMovie := FStream.Position;
    Letters('movi');
  end;
end;

procedure TAviFile.Write(Bitmap: TBitmap);
var
  Data: TMemoryStream;
  Zero: Byte;
begin
  Data := TMemoryStream.Create;
  try
    FPicture.Assign(Bitmap);
    FPicture.SaveToStream(Data);
    if FStream.Position + Data.Size > MostAvi then
      raise ESketchError.Create(
        '애니메이션이 AVI 파일에 들어가지 않습니다. 크기나 시간을 줄여 주세요.');
    SetLength(FIndex, Length(FIndex) + 1);
    FIndex[High(FIndex)].Place := FStream.Position - FMovie;
    FIndex[High(FIndex)].Size := Data.Size;
    FLargest := Max(FLargest, Data.Size);
    try
      Letters('00dc');
      Number(Data.Size);
      FStream.WriteBuffer(Data.Memory^, Data.Size);
      Zero := 0;
      if Odd(Data.Size) then FStream.WriteBuffer(Zero, 1);
    except
      on EStreamError do raise ESketchError.CreateFmt(CannotWrite, [FFileName]);
    end;
  finally
    Data.Free;
  end;
end;

procedure TAviFile.Close;
var
  I: Integer;
  Movie: LongWord;
begin
  try
    Movie := FStream.Position - FMovie;
    Letters('idx1');
    Number(Length(FIndex) * 16);
    for I := 0 to High(FIndex) do
    begin
      Letters('00dc');
      Number(IsKeyPicture);
      Number(FIndex[I].Place);
      Number(FIndex[I].Size);
    end;
    Header;
    Number(Movie);
  except
    on EStreamError do raise ESketchError.CreateFmt(CannotWrite, [FFileName]);
  end;
  FreeAndNil(FStream);
end;

{$ifdef DARWIN}
{ MP4. The classes of AVFoundation are not in the headers of Free Pascal, and the functions are
  looked for when they are needed, so that the IDE can load this unit. }

type
  TTime = record
    Value: Int64;
    Scale: Integer;
    Flags: LongWord;
    Epoch: Int64;
  end;

  TMp4File = class(TFilmFile)
  private
    FPool, FWriter, FInput, FAdaptor: Pointer;
    procedure Fail;
  protected
    procedure Write(Bitmap: TBitmap); override;
    procedure Close; override;
    procedure Drop; override;
  public
    constructor Create(const FileName: string; Width, Height, Rate: Integer); override;
  end;

  { Sends a message with this many words }
  TSend0 = function(Item, Name: Pointer): Pointer; cdecl;
  TSend1 = function(Item, Name, A: Pointer): Pointer; cdecl;
  TSend2 = function(Item, Name, A, B: Pointer): Pointer; cdecl;
  TSend3 = function(Item, Name, A, B, C: Pointer): Pointer; cdecl;
  TSendTime = procedure(Item, Name: Pointer; Time: TTime); cdecl;
  TSendPicture = function(Item, Name, Picture: Pointer; Time: TTime): ByteBool; cdecl;
  TSendAsk = function(Item, Name: Pointer): ByteBool; cdecl;
  TSendAsk1 = function(Item, Name, A: Pointer): ByteBool; cdecl;
  TSendFlag = procedure(Item, Name: Pointer; Value: ByteBool); cdecl;

const
  { kCVPixelFormatType_32BGRA }
  Bgra = $42475241;
  TimeIsValid = 1;
  { For each point of a picture, which leaves the edges sharp }
  BitsPerPixel = 0.25;
  StateFailed = 3;

var
  Tried, Loaded: Boolean;
  FindClass, FindName: function(Name: PAnsiChar): Pointer; cdecl;
  Send: Pointer;
  { The library, for the names of its settings }
  Movies: TLibHandle;
  CVPixelBufferCreate: function(Allocator: Pointer; Width, Height: NativeUInt;
    Kind: LongWord; Attributes: Pointer; out Buffer: Pointer): Integer; cdecl;
  CVPixelBufferLockBaseAddress, CVPixelBufferUnlockBaseAddress: function(Buffer: Pointer;
    Flags: UInt64): Integer; cdecl;
  CVPixelBufferGetBaseAddress: function(Buffer: Pointer): PByte; cdecl;
  CVPixelBufferGetBytesPerRow: function(Buffer: Pointer): NativeUInt; cdecl;
  CFRelease: procedure(Item: Pointer); cdecl;

function LoadMp4: Boolean;
const
  Frameworks = '/System/Library/Frameworks/';
var
  ObjC, Pictures, Base: TLibHandle;

  function Find(Handle: TLibHandle; const Name: string): Pointer;
  begin
    Result := GetProcedureAddress(Handle, Name);
    Loaded := Loaded and (Result <> nil);
  end;

begin
  if Tried then Exit(Loaded);
  Tried := True;
  ObjC := LoadLibrary('/usr/lib/libobjc.A.dylib');
  Movies := LoadLibrary(Frameworks + 'AVFoundation.framework/AVFoundation');
  Pictures := LoadLibrary(Frameworks + 'CoreVideo.framework/CoreVideo');
  Base := LoadLibrary(Frameworks + 'CoreFoundation.framework/CoreFoundation');
  Loaded := (ObjC <> NilHandle) and (Movies <> NilHandle) and (Pictures <> NilHandle) and
    (Base <> NilHandle);
  if not Loaded then Exit(False);
  FindClass := Find(ObjC, 'objc_getClass');
  FindName := Find(ObjC, 'sel_registerName');
  Send := Find(ObjC, 'objc_msgSend');
  CVPixelBufferCreate := Find(Pictures, 'CVPixelBufferCreate');
  CVPixelBufferLockBaseAddress := Find(Pictures, 'CVPixelBufferLockBaseAddress');
  CVPixelBufferUnlockBaseAddress := Find(Pictures, 'CVPixelBufferUnlockBaseAddress');
  CVPixelBufferGetBaseAddress := Find(Pictures, 'CVPixelBufferGetBaseAddress');
  CVPixelBufferGetBytesPerRow := Find(Pictures, 'CVPixelBufferGetBytesPerRow');
  CFRelease := Find(Base, 'CFRelease');
  Loaded := Loaded and (FindClass('AVAssetWriter') <> nil);
  Result := Loaded;
end;

function Tell(Item: Pointer; const Name: AnsiString): Pointer; overload;
begin
  Result := TSend0(Send)(Item, FindName(PAnsiChar(Name)));
end;

function Tell(Item: Pointer; const Name: AnsiString; A: Pointer): Pointer; overload;
begin
  Result := TSend1(Send)(Item, FindName(PAnsiChar(Name)), A);
end;

function Tell(Item: Pointer; const Name: AnsiString; A, B: Pointer): Pointer; overload;
begin
  Result := TSend2(Send)(Item, FindName(PAnsiChar(Name)), A, B);
end;

function Asks(Item: Pointer; const Name: AnsiString): Boolean;
begin
  Result := TSendAsk(Send)(Item, FindName(PAnsiChar(Name)));
end;

function Words(const Text: string): Pointer;
begin
  Result := Tell(FindClass('NSString'), 'stringWithUTF8String:',
    PAnsiChar(UTF8String(Text)));
end;

function Whole(Value: Int64): Pointer;
begin
  Result := Tell(FindClass('NSNumber'), 'numberWithLongLong:', Pointer(Value));
end;

function NewPool: Pointer;
begin
  Result := Tell(FindClass('NSAutoreleasePool'), 'new');
end;

{ Free Pascal raises an exception after some calculations with numbers that are too large, and
  the encoder of macOS counts on going on. }
function AllowAll: TFPUExceptionMask;
begin
  Result := SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow,
    exUnderflow, exPrecision]);
end;

{ The colors are those of HD video, also in a small one. }
procedure AddColors(Settings: Pointer);
const
  Names: array[0..2, 0..1] of string = (
    ('AVVideoColorPrimariesKey', 'AVVideoColorPrimaries_ITU_R_709_2'),
    ('AVVideoTransferFunctionKey', 'AVVideoTransferFunction_ITU_R_709_2'),
    ('AVVideoYCbCrMatrixKey', 'AVVideoYCbCrMatrix_ITU_R_709_2'));
var
  Colors: Pointer;
  Name, Value, Key: PPointer;
  I: Integer;
begin
  Key := GetProcedureAddress(Movies, 'AVVideoColorPropertiesKey');
  if Key = nil then Exit;
  Colors := Tell(FindClass('NSMutableDictionary'), 'dictionary');
  for I := 0 to High(Names) do
  begin
    Name := GetProcedureAddress(Movies, Names[I, 0]);
    Value := GetProcedureAddress(Movies, Names[I, 1]);
    if (Name = nil) or (Value = nil) then Exit;
    Tell(Colors, 'setObject:forKey:', Value^, Name^);
  end;
  Tell(Settings, 'setObject:forKey:', Colors, Key^);
end;

function TimeOf(Picture, Rate: Integer): TTime;
begin
  Result.Value := Picture;
  Result.Scale := Rate;
  Result.Flags := TimeIsValid;
  Result.Epoch := 0;
end;

constructor TMp4File.Create(const FileName: string; Width, Height, Rate: Integer);
var
  Settings, Quality, Address: Pointer;
  Mask: TFPUExceptionMask;
begin
  inherited Create(FileName, Width, Height, Rate);
  Mask := AllowAll;
  try
    if Odd(Width) or Odd(Height) then
      raise ESketchError.Create('MP4의 너비와 높이는 짝수여야 합니다.');
    if FileExists(WorkName) then DeleteFile(WorkName);
    FPool := NewPool;
    Address := Tell(FindClass('NSURL'), 'fileURLWithPath:', Words(WorkName));
    FWriter := TSend3(Send)(Tell(FindClass('AVAssetWriter'), 'alloc'),
      FindName('initWithURL:fileType:error:'), Address, Words('public.mpeg-4'), nil);
    if FWriter = nil then Fail;
    Quality := Tell(FindClass('NSMutableDictionary'), 'dictionary');
    Tell(Quality, 'setObject:forKey:', Whole(Max(1000000,
      Round(BitsPerPixel * Width * Height * Rate))), Words('AverageBitRate'));
    Settings := Tell(FindClass('NSMutableDictionary'), 'dictionary');
    Tell(Settings, 'setObject:forKey:', Words('avc1'), Words('AVVideoCodecKey'));
    Tell(Settings, 'setObject:forKey:', Whole(Width), Words('AVVideoWidthKey'));
    Tell(Settings, 'setObject:forKey:', Whole(Height), Words('AVVideoHeightKey'));
    Tell(Settings, 'setObject:forKey:', Quality, Words('AVVideoCompressionPropertiesKey'));
    AddColors(Settings);
    FInput := Tell(Tell(FindClass('AVAssetWriterInput'), 'alloc'),
      'initWithMediaType:outputSettings:', Words('vide'), Settings);
    if FInput = nil then Fail;
    TSendFlag(Send)(FInput, FindName('setExpectsMediaDataInRealTime:'), False);
    FAdaptor := Tell(Tell(FindClass('AVAssetWriterInputPixelBufferAdaptor'), 'alloc'),
      'initWithAssetWriterInput:sourcePixelBufferAttributes:', FInput, nil);
    if (FAdaptor = nil) or
      not TSendAsk1(Send)(FWriter, FindName('canAddInput:'), FInput) then Fail;
    Tell(FWriter, 'addInput:', FInput);
    if not Asks(FWriter, 'startWriting') then Fail;
    TSendTime(Send)(FWriter, FindName('startSessionAtSourceTime:'), TimeOf(0, Rate));
  finally
    SetExceptionMask(Mask);
  end;
end;

procedure TMp4File.Fail;
begin
  raise ESketchError.CreateFmt(CannotWrite, [FFileName]);
end;

procedure TMp4File.Write(Bitmap: TBitmap);
const
  { In thousandths of a second, before something must be wrong }
  MostWait = 30000;
var
  Pool, Picture: Pointer;
  Target: PByte;
  Y, Waited, Line: Integer;
  Mask: TFPUExceptionMask;
begin
  Mask := AllowAll;
  try
    Pool := NewPool;
    Picture := nil;
    try
      Waited := 0;
      while not Asks(FInput, 'isReadyForMoreMediaData') do
      begin
        if (Waited > MostWait) or (PtrUInt(Tell(FWriter, 'status')) = StateFailed) then Fail;
        Sleep(1);
        Inc(Waited);
      end;
      if (CVPixelBufferCreate(nil, Width, Height, Bgra, nil, Picture) <> 0) or
        (Picture = nil) then Fail;
      CVPixelBufferLockBaseAddress(Picture, 0);
      Target := CVPixelBufferGetBaseAddress(Picture);
      Line := CVPixelBufferGetBytesPerRow(Picture);
      Bitmap.PixelFormat := pf32bit;
      for Y := 0 to Height - 1 do
        Move(Bitmap.ScanLine[Y]^, Target[Y * Line], Width * 4);
      CVPixelBufferUnlockBaseAddress(Picture, 0);
      if not TSendPicture(Send)(FAdaptor,
        FindName('appendPixelBuffer:withPresentationTime:'), Picture,
        TimeOf(Count, Rate)) then Fail;
    finally
      if Picture <> nil then CFRelease(Picture);
      Tell(Pool, 'drain');
    end;
  finally
    SetExceptionMask(Mask);
  end;
end;

procedure TMp4File.Close;
var
  Done: Boolean;
  Mask: TFPUExceptionMask;
begin
  Mask := AllowAll;
  try
    Tell(FInput, 'markAsFinished');
    { The last picture is there as long as the others. }
    TSendTime(Send)(FWriter, FindName('endSessionAtSourceTime:'), TimeOf(Count, Rate));
    Done := Asks(FWriter, 'finishWriting');
    if not Done then Fail;
    Tell(FAdaptor, 'release');
    Tell(FInput, 'release');
    Tell(FWriter, 'release');
    FWriter := nil;
    Tell(FPool, 'drain');
  finally
    SetExceptionMask(Mask);
  end;
end;

procedure TMp4File.Drop;
const
  StateWriting = 1;
var
  Mask: TFPUExceptionMask;
begin
  Mask := AllowAll;
  try
    if FWriter <> nil then
    begin
      if PtrUInt(Tell(FWriter, 'status')) = StateWriting then Tell(FWriter, 'cancelWriting');
      if FAdaptor <> nil then Tell(FAdaptor, 'release');
      if FInput <> nil then Tell(FInput, 'release');
      Tell(FWriter, 'release');
    end;
    if FPool <> nil then Tell(FPool, 'drain');
    inherited Drop;
  finally
    SetExceptionMask(Mask);
  end;
end;
{$endif}

function HasMp4: Boolean;
begin
{$ifdef DARWIN}
  Result := LoadMp4;
{$else}
  Result := False;
{$endif}
end;

function FilmFileFor(const FileName: string): TFilmFileClass;
var
  Kind: string;
begin
  Kind := LowerCase(ExtractFileExt(FileName));
  Result := nil;
  if Kind = '.avi' then
    Result := TAviFile
  else if (Kind = '.png') or (Kind = '.jpg') or (Kind = '.jpeg') or (Kind = '.bmp') then
    Result := TPictureFiles
{$ifdef DARWIN}
  else if (Kind = '.mp4') and HasMp4 then
    Result := TMp4File
{$endif};
end;

function FilmEndings: TArray<string>;
begin
  Result := nil;
  if HasMp4 then Result := ['.mp4'];
  Result := Result + ['.avi', '.png', '.jpg'];
end;

end.
