{ Draws triangles, lines and flat pictures in space with OpenGL 3.2. Only this unit knows OpenGL, which it
  loads when the first picture is drawn. Scene3D.View has the control to draw in. }
unit Scene3D.Painter;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Graphics, Scene3D.Geometry;

const
  { What every graphics card with OpenGL 3.2 can hold }
  MaxPictureSide = 8192;

type
  ESceneError = class(Exception);

  TScenePainter = class;

  TSceneVertex = packed record
    X, Y, Z: Single;
    NormalX, NormalY, NormalZ: Single;
    { Red, green, blue and alpha }
    Color: array[0..3] of Byte;
  end;

  TScenePictureVertex = packed record
    X, Y, Z: Single;
    { The place in the picture, from 0 to 1. The first row of the bitmap is at 0. }
    Across, Down: Single;
  end;

  TLinePattern = (lpSolid, lpDotted, lpDashed);

  TSceneLineVertex = packed record
    { Both ends, for every corner of the strip that the line becomes }
    X1, Y1, Z1, X2, Y2, Z2: Single;
    { 0 or 1 along the line, and -1 or 1 to its side }
    Along, Side: Single;
    Width, Pattern: Single;
    Color: array[0..3] of Byte;
  end;

  { Something that stays in the memory of the graphics card until it changes. It belongs to
    the first painter that draws it. Positions are kept relative to Origin, so that they
    are exact far away from the middle of the world too. }
  TSceneItem = class
  private
    FArray, FBuffer: Cardinal;
    FOrigin: TVector3;
    FPainter: TScenePainter;
    FSent: Boolean;
  protected
    FCount: Integer;
    function VertexSize: Integer; virtual; abstract;
    function Data: Pointer; virtual; abstract;
    procedure DescribeVertex; virtual; abstract;
  public
    destructor Destroy; override;
    { Also forgets the origin }
    procedure Clear; virtual;
    { Can only change while the item is empty }
    procedure SetOrigin(const Value: TVector3);
    property Origin: TVector3 read FOrigin;
    { The number of corners }
    property Count: Integer read FCount;
  end;

  { Triangles. The front is the side from which A, B and C go against the clock. }
  TSceneMesh = class(TSceneItem)
  private
    FVertices: array of TSceneVertex;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    procedure AddTriangle(const A, B, C: TVector3; Color: TColor; Alpha: Byte = 255);
    { A flat outline without dents }
    procedure AddConvex(const Points: array of TVector3; Color: TColor; Alpha: Byte = 255);
  end;

  { Lines whose width is the same however far away they are }
  TSceneLines = class(TSceneItem)
  private
    FVertices: array of TSceneLineVertex;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    procedure AddLine(const A, B: TVector3; Color: TColor; Width: Single = 1;
      Pattern: TLinePattern = lpSolid);
  end;

  { A bitmap on a flat piece of space, such as a scanned plan on the ground. Both of its
    sides show it. }
  TScenePicture = class(TSceneItem)
  private
    FVertices: array[0..5] of TScenePictureVertex;
    FPixels: array of LongWord;
    FPixelWidth, FPixelHeight: Integer;
    FTexture: Cardinal;
    FTextureSent: Boolean;
    procedure SendTexture;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    { Takes a copy. A side longer than MaxPictureSide is halved until it fits. }
    procedure SetBitmap(Bitmap: TBitmap);
    { Where three of the corners go. The last one follows from them. }
    procedure SetCorners(const BottomLeft, BottomRight, TopLeft: TVector3);
    { The size that is drawn. Zero without a bitmap. }
    property PixelWidth: Integer read FPixelWidth;
    property PixelHeight: Integer read FPixelHeight;
  end;

  TSceneBackground = record
    { The sky at its highest point and at the horizon }
    SkyColor, HorizonColor: TColor;
    GroundColor: TColor;
    { Without it everything has the color of the ground. }
    ShowSky: Boolean;
  end;

  { Works while the OpenGL context that it was created in is the current one. That counts
    for freeing it, too. }
  TScenePainter = class
  private
    FCamera: TCamera3D;
    { An array, a buffer and a texture, or 0, for each item }
    FDead: array of Cardinal;
    FItems: TFPList;
    FPixelScale: Double;
    FSkyArray, FSkyProgram, FMeshProgram, FLineProgram, FPictureProgram: Cardinal;
    FWidth, FHeight: Integer;
    procedure DrawItem(Item: TSceneItem);
    procedure Forget(Item: TSceneItem);
    procedure FreeDead;
    procedure SendMatrix(AProgram: Cardinal; Item: TSceneItem);
  public
    constructor Create;
    destructor Destroy; override;
    { Forgets everything on the graphics card, because the context is gone already }
    procedure Abandon;
    { Begins a picture. The size is in real pixels, of which PixelScale are one pixel of
      the camera. }
    procedure BeginPicture(Camera: TCamera3D; Width, Height: Integer; PixelScale: Double);
    procedure DrawBackground(const Background: TSceneBackground);
    { BackColor is for the back of the triangles. clNone leaves them their own. Triangles
      that one can see through shall not hide what comes later: Hides is False for them. }
    procedure DrawMesh(Mesh: TSceneMesh; BackColor: TColor = clNone; Hides: Boolean = True);
    { OnTop draws the lines over everything that was drawn before. }
    procedure DrawLines(Lines: TSceneLines; OnTop: Boolean = False);
    { Opacity goes from 0 to 1. Faces of a mesh in the same plane cover the picture. }
    procedure DrawPicture(Picture: TScenePicture; Opacity: Single = 1);
    { Reads the picture as it is so far }
    procedure CopyTo(Bitmap: TBitmap);
    procedure EndPicture;
    property Camera: TCamera3D read FCamera;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

type
  TSceneFunctionFinder = function(Name: PAnsiChar): Pointer; cdecl;

var
  { Finds the functions of OpenGL in place of the library of the system, for tests }
  SceneFunctionFinder: TSceneFunctionFinder = nil;

implementation

uses
  dynlibs;

const
{$ifdef DARWIN}
  LibraryName = '/System/Library/Frameworks/OpenGL.framework/OpenGL';
{$else}
  LibraryName = 'libGL.so.1';
{$endif}

  GL_TRIANGLES = $0004;
  GL_LEQUAL = $0203;
  GL_SRC_ALPHA = $0302;
  GL_ONE_MINUS_SRC_ALPHA = $0303;
  GL_ONE = 1;
  GL_CULL_FACE = $0B44;
  GL_DEPTH_TEST = $0B71;
  GL_BLEND = $0BE2;
  GL_PACK_ALIGNMENT = $0D05;
  GL_UNSIGNED_BYTE = $1401;
  GL_FLOAT = $1406;
  GL_BGRA = $80E1;
  GL_POLYGON_OFFSET_FILL = $8037;
  GL_MULTISAMPLE = $809D;
  GL_ARRAY_BUFFER = $8892;
  GL_STATIC_DRAW = $88E4;
  GL_FRAGMENT_SHADER = $8B30;
  GL_VERTEX_SHADER = $8B31;
  GL_COMPILE_STATUS = $8B81;
  GL_LINK_STATUS = $8B82;
  GL_TEXTURE_2D = $0DE1;
  GL_TEXTURE0 = $84C0;
  GL_TEXTURE_MAG_FILTER = $2800;
  GL_TEXTURE_MIN_FILTER = $2801;
  GL_TEXTURE_WRAP_S = $2802;
  GL_TEXTURE_WRAP_T = $2803;
  GL_TEXTURE_MAX_ANISOTROPY = $84FE;
  GL_MAX_TEXTURE_MAX_ANISOTROPY = $84FF;
  GL_NUM_EXTENSIONS = $821D;
  GL_EXTENSIONS = $1F03;
  GL_LINEAR = $2601;
  GL_LINEAR_MIPMAP_LINEAR = $2703;
  GL_CLAMP_TO_EDGE = $812F;
  GL_RGBA8 = $8058;
  GL_UNPACK_ALIGNMENT = $0CF5;
  GL_COLOR_BUFFER_BIT = $4000;
  GL_DEPTH_BUFFER_BIT = $0100;

var
  glEnable, glDisable, glDepthFunc: procedure(Value: Cardinal); cdecl;
  glDepthMask: procedure(Value: Byte); cdecl;
  glClear: procedure(Mask: Cardinal); cdecl;
  glClearColor: procedure(R, G, B, A: Single); cdecl;
  glViewport: procedure(X, Y, W, H: Integer); cdecl;
  glBlendFuncSeparate: procedure(A, B, C, D: Cardinal); cdecl;
  glPolygonOffset: procedure(Factor, Units: Single); cdecl;
  glPixelStorei: procedure(Name: Cardinal; Value: Integer); cdecl;
  glReadPixels: procedure(X, Y, W, H: Integer; Format, Kind: Cardinal; Data: Pointer); cdecl;
  glDrawArrays: procedure(Mode: Cardinal; First, Count: Integer); cdecl;
  glGenVertexArrays, glGenBuffers, glDeleteVertexArrays, glDeleteBuffers:
    procedure(Count: Integer; Names: PCardinal); cdecl;
  glGenTextures, glDeleteTextures: procedure(Count: Integer; Names: PCardinal); cdecl;
  glActiveTexture, glGenerateMipmap: procedure(Value: Cardinal); cdecl;
  glBindTexture: procedure(Target, Name: Cardinal); cdecl;
  glTexParameteri: procedure(Target, Name: Cardinal; Value: Integer); cdecl;
  glTexImage2D: procedure(Target: Cardinal; Level, Inside, W, H, Border: Integer;
    Format, Kind: Cardinal; Data: Pointer); cdecl;
  glGetIntegerv: procedure(Name: Cardinal; Value: PInteger); cdecl;
  glGetStringi: function(Name, Index: Cardinal): PAnsiChar; cdecl;
  glUniform1i: procedure(Place, X: Integer); cdecl;
  glBindVertexArray, glUseProgram, glDeleteProgram, glDeleteShader, glCompileShader,
    glLinkProgram, glEnableVertexAttribArray: procedure(Name: Cardinal); cdecl;
  glBindBuffer, glAttachShader: procedure(A, B: Cardinal); cdecl;
  glBufferData: procedure(Target: Cardinal; Size: PtrInt; Data: Pointer; Usage: Cardinal); cdecl;
  glVertexAttribPointer: procedure(Index: Cardinal; Size: Integer; Kind: Cardinal;
    Normalized: Byte; Stride: Integer; Offset: Pointer); cdecl;
  glCreateShader: function(Kind: Cardinal): Cardinal; cdecl;
  glCreateProgram: function: Cardinal; cdecl;
  glShaderSource: procedure(Shader: Cardinal; Count: Integer; Text: PPAnsiChar;
    Lengths: PInteger); cdecl;
  glGetShaderiv, glGetProgramiv: procedure(Name, What: Cardinal; Value: PInteger); cdecl;
  glGetShaderInfoLog, glGetProgramInfoLog: procedure(Name: Cardinal; Size: Integer;
    Used: PInteger; Text: PAnsiChar); cdecl;
  glBindAttribLocation: procedure(Name, Index: Cardinal; Text: PAnsiChar); cdecl;
  glGetUniformLocation: function(Name: Cardinal; Text: PAnsiChar): Integer; cdecl;
  glUniform1f: procedure(Place: Integer; X: Single); cdecl;
  glUniform2f: procedure(Place: Integer; X, Y: Single); cdecl;
  glUniform3f: procedure(Place: Integer; X, Y, Z: Single); cdecl;
  glUniform4f: procedure(Place: Integer; X, Y, Z, W: Single); cdecl;
  glUniformMatrix4fv: procedure(Place, Count: Integer; Transpose: Byte; Data: PSingle); cdecl;

  Loaded: Boolean;

const
  { One triangle that covers the whole picture. Way is where a place looks to. }
  SkyVertex =
    '#version 150'#10 +
    'uniform vec3 forward, toRight, toTop, eye;'#10 +
    'uniform float parallel;'#10 +
    'out vec3 way;'#10 +
    'out float level;'#10 +
    'void main() {'#10 +
    '  vec2 p = vec2(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0);'#10 +
    '  vec3 side = toRight * p.x + toTop * p.y;'#10 +
    '  way = forward + side * (1.0 - parallel);'#10 +
    '  level = eye.z + side.z;'#10 +
    '  gl_Position = vec4(p, 0.0, 1.0);'#10 +
    '}';
  { In a parallel projection all places look the same way. When that is along the ground,
    the height decides. }
  SkyFragment =
    '#version 150'#10 +
    'uniform vec3 sky, horizon, ground;'#10 +
    'uniform float parallel;'#10 +
    'in vec3 way;'#10 +
    'in float level;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  float up = normalize(way).z;'#10 +
    '  if (parallel > 0.5 && abs(up) < 0.0001) up = level > 0.0 ? 0.0001 : -0.0001;'#10 +
    '  color = vec4(up > 0.0 ? mix(horizon, sky, pow(min(up * 2.2, 1.0), 0.7)) : ground, 1.0);'#10 +
    '}';

  MeshVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform vec3 offset;'#10 +
    'in vec3 position, normal;'#10 +
    'in vec4 paint;'#10 +
    'out vec3 across;'#10 +
    'out vec4 tint;'#10 +
    'void main() {'#10 +
    '  across = normal;'#10 +
    '  tint = paint;'#10 +
    '  gl_Position = matrix * vec4(position + offset, 1.0);'#10 +
    '}';
  { Light that comes from beside the camera, so that no side is dark }
  MeshFragment =
    '#version 150'#10 +
    'uniform vec3 light;'#10 +
    'uniform vec4 back;'#10 +
    'in vec3 across;'#10 +
    'in vec4 tint;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  vec4 base = gl_FrontFacing ? tint : vec4(mix(tint.rgb, back.rgb, back.a), tint.a);'#10 +
    '  float shade = 0.62 + 0.38 * abs(dot(normalize(across), light));'#10 +
    '  color = vec4(base.rgb * shade, base.a);'#10 +
    '}';

  { Cards draw lines only one pixel wide, so each one becomes a strip. The part behind the
    camera is cut off first, because it has no place in the picture. }
  LineVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform vec3 offset;'#10 +
    'uniform vec2 size;'#10 +
    'uniform float scale;'#10 +
    'in vec3 first, second;'#10 +
    'in vec4 shape;'#10 +
    'in vec4 paint;'#10 +
    'out vec4 tint;'#10 +
    'noperspective out float place;'#10 +
    'flat out float pattern;'#10 +
    'void main() {'#10 +
    '  vec4 a = matrix * vec4(first + offset, 1.0);'#10 +
    '  vec4 b = matrix * vec4(second + offset, 1.0);'#10 +
    '  float da = a.z + a.w, db = b.z + b.w;'#10 +
    '  tint = paint;'#10 +
    '  pattern = shape.w;'#10 +
    '  place = 0.0;'#10 +
    '  gl_Position = vec4(2.0, 2.0, 2.0, 1.0);'#10 +
    '  if (da <= 0.0 && db <= 0.0) return;'#10 +
    '  if (da < 0.0) a = mix(a, b, da / (da - db));'#10 +
    '  else if (db < 0.0) b = mix(b, a, db / (db - da));'#10 +
    '  a.w = max(a.w, 1e-6);'#10 +
    '  b.w = max(b.w, 1e-6);'#10 +
    '  vec2 pa = a.xy / a.w * size * 0.5, pb = b.xy / b.w * size * 0.5;'#10 +
    '  vec2 way = pb - pa;'#10 +
    '  float len = length(way);'#10 +
    '  way = len > 1e-6 ? way / len : vec2(1.0, 0.0);'#10 +
    '  vec4 p = shape.x < 0.5 ? a : b;'#10 +
    '  vec2 move = vec2(-way.y, way.x) * shape.y * shape.z * scale * 0.5;'#10 +
    '  p.xy += move / (size * 0.5) * p.w;'#10 +
    '  place = shape.x * len / scale;'#10 +
    '  gl_Position = p;'#10 +
    '}';
  LineFragment =
    '#version 150'#10 +
    'in vec4 tint;'#10 +
    'noperspective in float place;'#10 +
    'flat in float pattern;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  if (pattern > 1.5) { if (mod(place, 9.0) > 6.0) discard; }'#10 +
    '  else if (pattern > 0.5) { if (mod(place, 4.0) > 1.5) discard; }'#10 +
    '  color = tint;'#10 +
    '}';

  PictureVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform vec3 offset;'#10 +
    'in vec3 position;'#10 +
    'in vec2 place;'#10 +
    'out vec2 spot;'#10 +
    'void main() {'#10 +
    '  spot = place;'#10 +
    '  gl_Position = matrix * vec4(position + offset, 1.0);'#10 +
    '}';
  PictureFragment =
    '#version 150'#10 +
    'uniform sampler2D image;'#10 +
    'uniform float opacity;'#10 +
    'in vec2 spot;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  color = vec4(texture(image, spot).rgb, opacity);'#10 +
    '}';

procedure LoadLibraryOnce;
var
  Handle: TLibHandle;

  procedure Get(var Method; const Name: string);
  var
    Address: Pointer;
  begin
    if Assigned(SceneFunctionFinder) then
      Address := SceneFunctionFinder(PAnsiChar(AnsiString(Name)))
    else
      Address := GetProcedureAddress(Handle, Name);
    if Address = nil then
      raise ESceneError.CreateFmt('OpenGL has no function %s.', [Name]);
    Pointer(Method) := Address;
  end;

begin
  if Loaded then Exit;
  Handle := NilHandle;
  if not Assigned(SceneFunctionFinder) then
  begin
    Handle := LoadLibrary(LibraryName);
    if Handle = NilHandle then
      raise ESceneError.Create('OpenGL is not available on this computer.');
  end;
  Get(glEnable, 'glEnable');
  Get(glDisable, 'glDisable');
  Get(glDepthFunc, 'glDepthFunc');
  Get(glDepthMask, 'glDepthMask');
  Get(glClear, 'glClear');
  Get(glClearColor, 'glClearColor');
  Get(glViewport, 'glViewport');
  Get(glBlendFuncSeparate, 'glBlendFuncSeparate');
  Get(glPolygonOffset, 'glPolygonOffset');
  Get(glPixelStorei, 'glPixelStorei');
  Get(glReadPixels, 'glReadPixels');
  Get(glDrawArrays, 'glDrawArrays');
  Get(glGenVertexArrays, 'glGenVertexArrays');
  Get(glGenBuffers, 'glGenBuffers');
  Get(glDeleteVertexArrays, 'glDeleteVertexArrays');
  Get(glDeleteBuffers, 'glDeleteBuffers');
  Get(glBindVertexArray, 'glBindVertexArray');
  Get(glUseProgram, 'glUseProgram');
  Get(glDeleteProgram, 'glDeleteProgram');
  Get(glDeleteShader, 'glDeleteShader');
  Get(glCompileShader, 'glCompileShader');
  Get(glLinkProgram, 'glLinkProgram');
  Get(glEnableVertexAttribArray, 'glEnableVertexAttribArray');
  Get(glBindBuffer, 'glBindBuffer');
  Get(glAttachShader, 'glAttachShader');
  Get(glBufferData, 'glBufferData');
  Get(glVertexAttribPointer, 'glVertexAttribPointer');
  Get(glCreateShader, 'glCreateShader');
  Get(glCreateProgram, 'glCreateProgram');
  Get(glShaderSource, 'glShaderSource');
  Get(glGetShaderiv, 'glGetShaderiv');
  Get(glGetProgramiv, 'glGetProgramiv');
  Get(glGetShaderInfoLog, 'glGetShaderInfoLog');
  Get(glGetProgramInfoLog, 'glGetProgramInfoLog');
  Get(glBindAttribLocation, 'glBindAttribLocation');
  Get(glGetUniformLocation, 'glGetUniformLocation');
  Get(glGenTextures, 'glGenTextures');
  Get(glDeleteTextures, 'glDeleteTextures');
  Get(glActiveTexture, 'glActiveTexture');
  Get(glGenerateMipmap, 'glGenerateMipmap');
  Get(glBindTexture, 'glBindTexture');
  Get(glTexParameteri, 'glTexParameteri');
  Get(glTexImage2D, 'glTexImage2D');
  Get(glGetIntegerv, 'glGetIntegerv');
  Get(glGetStringi, 'glGetStringi');
  Get(glUniform1i, 'glUniform1i');
  Get(glUniform1f, 'glUniform1f');
  Get(glUniform2f, 'glUniform2f');
  Get(glUniform3f, 'glUniform3f');
  Get(glUniform4f, 'glUniform4f');
  Get(glUniformMatrix4fv, 'glUniformMatrix4fv');
  Loaded := True;
end;

{ Inputs are the names of the attributes in the order of their numbers. }
function BuildProgram(const Vertex, Fragment: AnsiString;
  const Inputs: array of AnsiString): Cardinal;
var
  Shaders: array[0..1] of Cardinal;
  Log: array[0..1023] of AnsiChar;
  Text: PAnsiChar;
  I, Done: Integer;
begin
  Result := glCreateProgram();
  for I := 0 to 1 do
  begin
    if I = 0 then
    begin
      Shaders[I] := glCreateShader(GL_VERTEX_SHADER);
      Text := PAnsiChar(Vertex);
    end
    else
    begin
      Shaders[I] := glCreateShader(GL_FRAGMENT_SHADER);
      Text := PAnsiChar(Fragment);
    end;
    glShaderSource(Shaders[I], 1, @Text, nil);
    glCompileShader(Shaders[I]);
    Done := 0;
    glGetShaderiv(Shaders[I], GL_COMPILE_STATUS, @Done);
    if Done = 0 then
    begin
      Log[0] := #0;
      glGetShaderInfoLog(Shaders[I], SizeOf(Log), nil, @Log);
      raise ESceneError.Create('OpenGL: ' + string(PAnsiChar(@Log)));
    end;
    glAttachShader(Result, Shaders[I]);
  end;
  for I := 0 to High(Inputs) do
    glBindAttribLocation(Result, I, PAnsiChar(Inputs[I]));
  glLinkProgram(Result);
  Done := 0;
  glGetProgramiv(Result, GL_LINK_STATUS, @Done);
  if Done = 0 then
  begin
    Log[0] := #0;
    glGetProgramInfoLog(Result, SizeOf(Log), nil, @Log);
    raise ESceneError.Create('OpenGL: ' + string(PAnsiChar(@Log)));
  end;
  { They live on as parts of the program. }
  glDeleteShader(Shaders[0]);
  glDeleteShader(Shaders[1]);
end;

procedure SendVector(AProgram: Cardinal; const Name: AnsiString; const V: TVector3);
begin
  glUniform3f(glGetUniformLocation(AProgram, PAnsiChar(Name)), V.X, V.Y, V.Z);
end;

procedure SendColor(AProgram: Cardinal; const Name: AnsiString; Color: TColor);
begin
  Color := ColorToRGB(Color);
  glUniform3f(glGetUniformLocation(AProgram, PAnsiChar(Name)), (Color and $FF) / 255,
    (Color shr 8 and $FF) / 255, (Color shr 16 and $FF) / 255);
end;

{ TSceneItem }

destructor TSceneItem.Destroy;
begin
  if FPainter <> nil then
    FPainter.Forget(Self);
  inherited Destroy;
end;

procedure TSceneItem.Clear;
begin
  FCount := 0;
  FSent := False;
  FOrigin := Vector3(0, 0, 0);
end;

procedure TSceneItem.SetOrigin(const Value: TVector3);
begin
  if FCount > 0 then
    raise ESceneError.Create('The origin can only change while there is nothing to draw.');
  FOrigin := Value;
end;

{ TSceneMesh }

function TSceneMesh.VertexSize: Integer;
begin
  Result := SizeOf(TSceneVertex);
end;

function TSceneMesh.Data: Pointer;
begin
  Result := @FVertices[0];
end;

procedure TSceneMesh.DescribeVertex;
begin
  glVertexAttribPointer(0, 3, GL_FLOAT, 0, SizeOf(TSceneVertex), nil);
  glVertexAttribPointer(1, 3, GL_FLOAT, 0, SizeOf(TSceneVertex), Pointer(12));
  glVertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, 1, SizeOf(TSceneVertex), Pointer(24));
  glEnableVertexAttribArray(0);
  glEnableVertexAttribArray(1);
  glEnableVertexAttribArray(2);
end;

procedure TSceneMesh.AddTriangle(const A, B, C: TVector3; Color: TColor; Alpha: Byte);
var
  Vertex: TSceneVertex;
  Normal: TVector3;

  procedure Add(const P: TVector3);
  begin
    Vertex.X := P.X - FOrigin.X;
    Vertex.Y := P.Y - FOrigin.Y;
    Vertex.Z := P.Z - FOrigin.Z;
    FVertices[FCount] := Vertex;
    Inc(FCount);
  end;

begin
  Normal := Normalize3(Cross3(Sub3(B, A), Sub3(C, A)));
  Vertex.NormalX := Normal.X;
  Vertex.NormalY := Normal.Y;
  Vertex.NormalZ := Normal.Z;
  Color := ColorToRGB(Color);
  Vertex.Color[0] := Color and $FF;
  Vertex.Color[1] := Color shr 8 and $FF;
  Vertex.Color[2] := Color shr 16 and $FF;
  Vertex.Color[3] := Alpha;
  if FCount + 3 > Length(FVertices) then
    SetLength(FVertices, Max(48, FCount * 2));
  Add(A);
  Add(B);
  Add(C);
  FSent := False;
end;

procedure TSceneMesh.AddConvex(const Points: array of TVector3; Color: TColor; Alpha: Byte);
var
  I: Integer;
begin
  for I := 2 to High(Points) do
    AddTriangle(Points[0], Points[I - 1], Points[I], Color, Alpha);
end;

{ TSceneLines }

function TSceneLines.VertexSize: Integer;
begin
  Result := SizeOf(TSceneLineVertex);
end;

function TSceneLines.Data: Pointer;
begin
  Result := @FVertices[0];
end;

procedure TSceneLines.DescribeVertex;
begin
  glVertexAttribPointer(0, 3, GL_FLOAT, 0, SizeOf(TSceneLineVertex), nil);
  glVertexAttribPointer(1, 3, GL_FLOAT, 0, SizeOf(TSceneLineVertex), Pointer(12));
  glVertexAttribPointer(2, 4, GL_FLOAT, 0, SizeOf(TSceneLineVertex), Pointer(24));
  glVertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, 1, SizeOf(TSceneLineVertex), Pointer(40));
  glEnableVertexAttribArray(0);
  glEnableVertexAttribArray(1);
  glEnableVertexAttribArray(2);
  glEnableVertexAttribArray(3);
end;

procedure TSceneLines.AddLine(const A, B: TVector3; Color: TColor; Width: Single;
  Pattern: TLinePattern);
const
  Corners: array[0..5, 0..1] of Single =
    ((0, -1), (1, -1), (1, 1), (0, -1), (1, 1), (0, 1));
var
  Vertex: TSceneLineVertex;
  I: Integer;
begin
  Vertex.X1 := A.X - FOrigin.X;
  Vertex.Y1 := A.Y - FOrigin.Y;
  Vertex.Z1 := A.Z - FOrigin.Z;
  Vertex.X2 := B.X - FOrigin.X;
  Vertex.Y2 := B.Y - FOrigin.Y;
  Vertex.Z2 := B.Z - FOrigin.Z;
  Vertex.Width := Width;
  Vertex.Pattern := Ord(Pattern);
  Color := ColorToRGB(Color);
  Vertex.Color[0] := Color and $FF;
  Vertex.Color[1] := Color shr 8 and $FF;
  Vertex.Color[2] := Color shr 16 and $FF;
  Vertex.Color[3] := 255;
  if FCount + 6 > Length(FVertices) then
    SetLength(FVertices, Max(48, FCount * 2));
  for I := 0 to 5 do
  begin
    Vertex.Along := Corners[I, 0];
    Vertex.Side := Corners[I, 1];
    FVertices[FCount + I] := Vertex;
  end;
  Inc(FCount, 6);
  FSent := False;
end;

{ TScenePicture }

function TScenePicture.VertexSize: Integer;
begin
  Result := SizeOf(TScenePictureVertex);
end;

function TScenePicture.Data: Pointer;
begin
  Result := @FVertices[0];
end;

procedure TScenePicture.DescribeVertex;
begin
  glVertexAttribPointer(0, 3, GL_FLOAT, 0, SizeOf(TScenePictureVertex), nil);
  glVertexAttribPointer(1, 2, GL_FLOAT, 0, SizeOf(TScenePictureVertex), Pointer(12));
  glEnableVertexAttribArray(0);
  glEnableVertexAttribArray(1);
end;

procedure TScenePicture.SetBitmap(Bitmap: TBitmap);
var
  Source: TBitmap;
  Row: PLongWord;
  X, Y: Integer;

  { Each new pixel is the middle of four. }
  procedure Halve;
  var
    X, Y, Wide, High, X2, Y2, Part: Integer;
    A, B, C, D, Mixed: LongWord;
  begin
    Wide := Max(1, FPixelWidth div 2);
    High := Max(1, FPixelHeight div 2);
    { The place that is written is never after one that is still to be read. }
    for Y := 0 to High - 1 do
      for X := 0 to Wide - 1 do
      begin
        X2 := Min(X * 2 + 1, FPixelWidth - 1);
        Y2 := Min(Y * 2 + 1, FPixelHeight - 1);
        A := FPixels[Y * 2 * FPixelWidth + X * 2];
        B := FPixels[Y * 2 * FPixelWidth + X2];
        C := FPixels[Y2 * FPixelWidth + X * 2];
        D := FPixels[Y2 * FPixelWidth + X2];
        Mixed := $FF000000;
        for Part := 0 to 2 do
          Mixed := Mixed or ((A shr (Part * 8) and $FF + B shr (Part * 8) and $FF +
            C shr (Part * 8) and $FF + D shr (Part * 8) and $FF + 2) div 4) shl (Part * 8);
        FPixels[Y * Wide + X] := Mixed;
      end;
    FPixelWidth := Wide;
    FPixelHeight := High;
    SetLength(FPixels, Wide * High);
  end;

begin
  FPixels := nil;
  FPixelWidth := 0;
  FPixelHeight := 0;
  FTextureSent := False;
  if (Bitmap = nil) or (Bitmap.Width <= 0) or (Bitmap.Height <= 0) then Exit;
  Source := Bitmap;
  try
    if Bitmap.PixelFormat <> pf32bit then
    begin
      Source := TBitmap.Create;
      Source.Assign(Bitmap);
      Source.PixelFormat := pf32bit;
    end;
    SetLength(FPixels, Source.Width * Source.Height);
    FPixelWidth := Source.Width;
    FPixelHeight := Source.Height;
    for Y := 0 to FPixelHeight - 1 do
    begin
      Row := Source.ScanLine[Y];
      for X := 0 to FPixelWidth - 1 do
        FPixels[Y * FPixelWidth + X] := Row[X] or $FF000000;
    end;
  finally
    if Source <> Bitmap then Source.Free;
  end;
  while Max(FPixelWidth, FPixelHeight) > MaxPictureSide do
    Halve;
end;

procedure TScenePicture.SetCorners(const BottomLeft, BottomRight, TopLeft: TVector3);

  procedure Put(Index: Integer; const P: TVector3; Across, Down: Single);
  begin
    FVertices[Index].X := P.X - FOrigin.X;
    FVertices[Index].Y := P.Y - FOrigin.Y;
    FVertices[Index].Z := P.Z - FOrigin.Z;
    FVertices[Index].Across := Across;
    FVertices[Index].Down := Down;
  end;

var
  TopRight: TVector3;
begin
  TopRight := Add3(BottomRight, Sub3(TopLeft, BottomLeft));
  Clear;
  SetOrigin(BottomLeft);
  Put(0, BottomLeft, 0, 1);
  Put(1, BottomRight, 1, 1);
  Put(2, TopRight, 1, 0);
  Put(3, BottomLeft, 0, 1);
  Put(4, TopRight, 1, 0);
  Put(5, TopLeft, 0, 0);
  FCount := 6;
end;

procedure TScenePicture.SendTexture;

  { Without it the ground gets blurred where one looks along it. }
  function HasAnisotropy: Boolean;
  var
    I, Number: Integer;
    Name: string;
  begin
    Result := False;
    Number := 0;
    glGetIntegerv(GL_NUM_EXTENSIONS, @Number);
    for I := 0 to Number - 1 do
    begin
      Name := string(glGetStringi(GL_EXTENSIONS, I));
      Result := (Name = 'GL_EXT_texture_filter_anisotropic') or
        (Name = 'GL_ARB_texture_filter_anisotropic');
      if Result then Exit;
    end;
  end;

var
  Most: Integer;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D, FTexture);
  if FTextureSent then Exit;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, FPixelWidth, FPixelHeight, 0, GL_BGRA,
    GL_UNSIGNED_BYTE, @FPixels[0]);
  glGenerateMipmap(GL_TEXTURE_2D);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  if HasAnisotropy then
  begin
    Most := 1;
    glGetIntegerv(GL_MAX_TEXTURE_MAX_ANISOTROPY, @Most);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_ANISOTROPY, Min(Most, 8));
  end;
  FTextureSent := True;
end;

{ TScenePainter }

constructor TScenePainter.Create;
begin
  inherited Create;
  FItems := TFPList.Create;
  LoadLibraryOnce;
  glGenVertexArrays(1, @FSkyArray);
  { Some systems want an array for checking a program. }
  glBindVertexArray(FSkyArray);
  FSkyProgram := BuildProgram(SkyVertex, SkyFragment, []);
  FMeshProgram := BuildProgram(MeshVertex, MeshFragment, ['position', 'normal', 'paint']);
  FLineProgram := BuildProgram(LineVertex, LineFragment, ['first', 'second', 'shape', 'paint']);
  FPictureProgram := BuildProgram(PictureVertex, PictureFragment, ['position', 'place']);
end;

destructor TScenePainter.Destroy;
begin
  if FItems <> nil then
  begin
    while FItems.Count > 0 do
      Forget(TSceneItem(FItems.Last));
    if FSkyArray <> 0 then
    begin
      FreeDead;
      glDeleteVertexArrays(1, @FSkyArray);
    end;
    if FSkyProgram <> 0 then glDeleteProgram(FSkyProgram);
    if FMeshProgram <> 0 then glDeleteProgram(FMeshProgram);
    if FLineProgram <> 0 then glDeleteProgram(FLineProgram);
    if FPictureProgram <> 0 then glDeleteProgram(FPictureProgram);
  end;
  FItems.Free;
  inherited Destroy;
end;

procedure TScenePainter.Abandon;
begin
  while FItems.Count > 0 do
    Forget(TSceneItem(FItems.Last));
  FDead := nil;
  FSkyArray := 0;
  FSkyProgram := 0;
  FMeshProgram := 0;
  FLineProgram := 0;
  FPictureProgram := 0;
end;

{ An item can be freed at any time, but the memory of the card only while drawing. }
procedure TScenePainter.Forget(Item: TSceneItem);
var
  Texture: Cardinal;
begin
  Texture := 0;
  if Item is TScenePicture then
  begin
    Texture := TScenePicture(Item).FTexture;
    TScenePicture(Item).FTexture := 0;
    TScenePicture(Item).FTextureSent := False;
  end;
  SetLength(FDead, Length(FDead) + 3);
  FDead[High(FDead) - 2] := Item.FArray;
  FDead[High(FDead) - 1] := Item.FBuffer;
  FDead[High(FDead)] := Texture;
  FItems.Remove(Item);
  Item.FPainter := nil;
  Item.FArray := 0;
  Item.FBuffer := 0;
  Item.FSent := False;
end;

procedure TScenePainter.FreeDead;
var
  I: Integer;
begin
  for I := 0 to Length(FDead) div 3 - 1 do
  begin
    if FDead[I * 3] <> 0 then
    begin
      glDeleteVertexArrays(1, @FDead[I * 3]);
      glDeleteBuffers(1, @FDead[I * 3 + 1]);
    end;
    if FDead[I * 3 + 2] <> 0 then
      glDeleteTextures(1, @FDead[I * 3 + 2]);
  end;
  FDead := nil;
end;

procedure TScenePainter.BeginPicture(Camera: TCamera3D; Width, Height: Integer;
  PixelScale: Double);
begin
  FCamera := Camera;
  FWidth := Max(1, Width);
  FHeight := Max(1, Height);
  FPixelScale := PixelScale;
  FreeDead;
  glViewport(0, 0, FWidth, FHeight);
  glDepthMask(1);
  glClearColor(1, 1, 1, 1);
  glClear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT);
  glEnable(GL_DEPTH_TEST);
  glDepthFunc(GL_LEQUAL);
  glDisable(GL_CULL_FACE);
  glEnable(GL_MULTISAMPLE);
  glEnable(GL_BLEND);
  glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
end;

procedure TScenePainter.EndPicture;
begin
  glBindVertexArray(0);
  glUseProgram(0);
  FCamera := nil;
end;

procedure TScenePainter.DrawBackground(const Background: TSceneBackground);
var
  ToRight, ToTop: TVector3;
begin
  glUseProgram(FSkyProgram);
  FCamera.GetEdges(ToRight, ToTop);
  SendVector(FSkyProgram, 'forward', FCamera.Forward);
  SendVector(FSkyProgram, 'toRight', ToRight);
  SendVector(FSkyProgram, 'toTop', ToTop);
  SendVector(FSkyProgram, 'eye', FCamera.Eye);
  glUniform1f(glGetUniformLocation(FSkyProgram, 'parallel'),
    Ord(FCamera.Projection = pkParallel));
  SendColor(FSkyProgram, 'ground', Background.GroundColor);
  if Background.ShowSky then
  begin
    SendColor(FSkyProgram, 'sky', Background.SkyColor);
    SendColor(FSkyProgram, 'horizon', Background.HorizonColor);
  end
  else
  begin
    SendColor(FSkyProgram, 'sky', Background.GroundColor);
    SendColor(FSkyProgram, 'horizon', Background.GroundColor);
  end;
  glDisable(GL_DEPTH_TEST);
  glDepthMask(0);
  glBindVertexArray(FSkyArray);
  glDrawArrays(GL_TRIANGLES, 0, 3);
  glDepthMask(1);
  glEnable(GL_DEPTH_TEST);
end;

procedure TScenePainter.SendMatrix(AProgram: Cardinal; Item: TSceneItem);
var
  Matrix: TMatrix4;
begin
  Matrix := FCamera.RelativeMatrix;
  glUniformMatrix4fv(glGetUniformLocation(AProgram, 'matrix'), 1, 0, @Matrix[0]);
  SendVector(AProgram, 'offset', Sub3(Item.FOrigin, FCamera.Eye));
end;

procedure TScenePainter.DrawItem(Item: TSceneItem);
begin
  if Item.FPainter <> Self then
  begin
    if Item.FPainter <> nil then
      raise ESceneError.Create('Another view draws this already.');
    Item.FPainter := Self;
    FItems.Add(Item);
    glGenVertexArrays(1, @Item.FArray);
    glGenBuffers(1, @Item.FBuffer);
    Item.FSent := False;
  end;
  glBindVertexArray(Item.FArray);
  if not Item.FSent then
  begin
    glBindBuffer(GL_ARRAY_BUFFER, Item.FBuffer);
    glBufferData(GL_ARRAY_BUFFER, PtrInt(Item.FCount) * Item.VertexSize, Item.Data,
      GL_STATIC_DRAW);
    Item.DescribeVertex;
    Item.FSent := True;
  end;
  glDrawArrays(GL_TRIANGLES, 0, Item.FCount);
end;

procedure TScenePainter.DrawMesh(Mesh: TSceneMesh; BackColor: TColor; Hides: Boolean);
var
  Light: TVector3;
  Mixed: Single;
begin
  if Mesh.Count = 0 then Exit;
  glUseProgram(FMeshProgram);
  SendMatrix(FMeshProgram, Mesh);
  Light := Normalize3(Add3(Scale3(FCamera.Forward, -1),
    Add3(Scale3(FCamera.Right, -0.45), Scale3(FCamera.Up, 0.65))));
  SendVector(FMeshProgram, 'light', Light);
  Mixed := 1;
  if BackColor = clNone then
  begin
    Mixed := 0;
    BackColor := clBlack;
  end;
  BackColor := ColorToRGB(BackColor);
  glUniform4f(glGetUniformLocation(FMeshProgram, 'back'), (BackColor and $FF) / 255,
    (BackColor shr 8 and $FF) / 255, (BackColor shr 16 and $FF) / 255, Mixed);
  { Lines on the edge of a face shall not sink into it. }
  glEnable(GL_POLYGON_OFFSET_FILL);
  glPolygonOffset(1, 1);
  glDepthMask(Ord(Hides));
  DrawItem(Mesh);
  glDepthMask(1);
  glDisable(GL_POLYGON_OFFSET_FILL);
end;

procedure TScenePainter.DrawLines(Lines: TSceneLines; OnTop: Boolean);
begin
  if Lines.Count = 0 then Exit;
  glUseProgram(FLineProgram);
  SendMatrix(FLineProgram, Lines);
  glUniform2f(glGetUniformLocation(FLineProgram, 'size'), FWidth, FHeight);
  glUniform1f(glGetUniformLocation(FLineProgram, 'scale'), FPixelScale);
  if OnTop then
    glDisable(GL_DEPTH_TEST);
  DrawItem(Lines);
  glEnable(GL_DEPTH_TEST);
end;

procedure TScenePainter.DrawPicture(Picture: TScenePicture; Opacity: Single);
begin
  if (Picture.Count = 0) or (Picture.PixelWidth = 0) then Exit;
  if (Picture.FPainter <> nil) and (Picture.FPainter <> Self) then
    raise ESceneError.Create('Another view draws this already.');
  glUseProgram(FPictureProgram);
  SendMatrix(FPictureProgram, Picture);
  glActiveTexture(GL_TEXTURE0);
  Picture.SendTexture;
  glUniform1i(glGetUniformLocation(FPictureProgram, 'image'), 0);
  glUniform1f(glGetUniformLocation(FPictureProgram, 'opacity'), EnsureRange(Opacity, 0, 1));
  glEnable(GL_POLYGON_OFFSET_FILL);
  glPolygonOffset(2, 2);
  DrawItem(Picture);
  glDisable(GL_POLYGON_OFFSET_FILL);
  glBindTexture(GL_TEXTURE_2D, 0);
end;

procedure TScenePainter.CopyTo(Bitmap: TBitmap);
var
  Pixels: array of LongWord;
  Row: PLongWord;
  X, Y: Integer;
begin
  Pixels := nil;
  SetLength(Pixels, FWidth * FHeight);
  glPixelStorei(GL_PACK_ALIGNMENT, 4);
  glReadPixels(0, 0, FWidth, FHeight, GL_BGRA, GL_UNSIGNED_BYTE, @Pixels[0]);
  Bitmap.PixelFormat := pf32bit;
  Bitmap.SetSize(FWidth, FHeight);
  { OpenGL counts from the bottom. }
  for Y := 0 to FHeight - 1 do
  begin
    Row := Bitmap.ScanLine[Y];
    for X := 0 to FWidth - 1 do
      Row[X] := Pixels[(FHeight - 1 - Y) * FWidth + X] or $FF000000;
  end;
end;

end.
