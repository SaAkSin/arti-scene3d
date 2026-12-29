{ Draws triangles, lines, flat pictures and texts in space with OpenGL 3.2. Only this unit
  knows OpenGL, which it loads when the first picture is drawn. Scene3D.View has the control
  to draw in. }
unit Scene3D.Painter;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Graphics, Vcl.Backend, Scene3D.Geometry,
  Scene3D.Order, Scene3D.Light;

const
  { So many maps of shadows for what is near }
  NearMaps = 4;
  { What every graphics card with OpenGL 3.2 can hold }
  MaxPictureSide = 8192;

type
  ESceneError = class(Exception);

  TScenePixels = array of LongWord;

  TScenePainter = class;

  TSceneVertex = packed record
    X, Y, Z: Single;
    NormalX, NormalY, NormalZ: Single;
    { Red, green, blue and alpha }
    Color: array[0..3] of Byte;
    { The place in a texture, after dividing both by Depth. A texture is 1 wide and high,
      and goes on in all directions. Its first row is at the top, where Up is 1. }
    Across, Up, Depth: Single;
  end;

  TScenePictureVertex = packed record
    X, Y, Z: Single;
    { The place in the picture, from 0 to 1. The first row of the bitmap is at 0. }
    Across, Down: Single;
  end;

  TSceneTextVertex = packed record
    X, Y, Z: Single;
    { The place in the sheet of letters, in pixels }
    Across, Down: Single;
    Color: array[0..3] of Byte;
  end;

  TSceneLineVertex = packed record
    { Both ends, for every corner of the strip that the line becomes }
    X1, Y1, Z1, X2, Y2, Z2: Single;
    { 0 or 1 along the line, and -1 or 1 to its side }
    Along, Side: Single;
    { Pattern is one of TLinePattern. }
    Width, Pattern: Single;
    Color: array[0..3] of Byte;
  end;

  TSceneProfileVertex = packed record
    Line: TSceneLineVertex;
    { The faces beside the line, in steps of 1 / 32767. The last number of the first one is
      not 0 for a line that is always seen. }
    Normal1, Normal2: array[0..3] of SmallInt;
  end;

  TSceneCurveVertex = packed record
    Edge: TSceneProfileVertex;
    { Of the whole curve }
    Middle: array[0..2] of Single;
    Total: Single;
    { Where the line begins and ends in it, from 0 to 1, whether the curve comes back to its
      beginning, and the number of the curve }
    From, To_, Closed, Number: Single;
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
    { Only some items have one. }
    FTexture: Cardinal;
    FTextureSent: Boolean;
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

  { Some corners of a mesh that lie in one plane, and those around them in the space of the
    mesh }
  TMeshPiece = record
    First, Count: Integer;
    Outline: TCorners;
  end;
  TMeshPieces = array of TMeshPiece;

  { Triangles. The front is the side from which A, B and C go against the clock. }
  TSceneMesh = class(TSceneItem)
  private
    FVertices: array of TSceneVertex;
    FPieces: TMeshPieces;
    { How many corners the pieces are from }
    FNumPieced: Integer;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    procedure AddTriangle(const A, B, C: TVector3; Color: TColor; Alpha: Byte = 255);
    { One corner of three, with a normal of its own for round surfaces, and with a place in
      the texture, which stands for (X / Z, Y / Z) }
    procedure AddCorner(const P, Normal, Spot: TVector3; Color: TColor; Alpha: Byte = 255);
    { A flat outline without dents }
    procedure AddConvex(const Points: array of TVector3; Color: TColor; Alpha: Byte = 255);
    procedure Clear; override;
    { All of it, in pieces that are flat. They are for drawing those behind others first when
      one can see through them. }
    function Pieces: TMeshPieces;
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
    { With Curved it is a part of a curve, which has no thick ends and does not go on. }
    procedure AddLine(const A, B: TVector3; Color: TColor; Width: Single = 1;
      Pattern: TLinePattern = lpSolid; Curved: Boolean = False);
  end;

  { The edges inside of a round surface. Each one is only seen while one of the two faces
    beside it looks to the camera and the other one away, so that together they show where
    the surface ends in the picture. }
  TSceneProfiles = class(TSceneItem)
  private
    FVertices: array of TSceneProfileVertex;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    { With Always the line is seen from everywhere, but it only has its width while it is
      where the surface ends. Else the width is 1. }
    procedure AddLine(const A, B, Normal1, Normal2: TVector3; Color: TColor;
      Width: Single = 1; Pattern: TLinePattern = lpSolid; Always: Boolean = False;
      Curved: Boolean = False);
  end;

  { Curves that are made of short lines, and drawn with one stroke each }
  TSceneCurves = class(TSceneItem)
  private
    FVertices: array of TSceneCurveVertex;
    FMiddle: TVector3;
    FTotal, FDone: Double;
    FClosed: Boolean;
    FNumber: Integer;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    procedure Clear; override;
    { Total is how long all of the lines are that follow, one after the other. Middle is
      where the curve is about. }
    procedure BeginCurve(const Middle: TVector3; Total: Double; Closed: Boolean);
    { The same as for TSceneProfiles }
    procedure AddLine(const A, B, Normal1, Normal2: TVector3; Color: TColor;
      Width: Single = 1; Always: Boolean = False);
  end;

  { A bitmap on a flat piece of space, such as a scanned plan on the ground. Both of its
    sides show it. }
  TScenePicture = class(TSceneItem)
  private
    FVertices: array[0..5] of TScenePictureVertex;
    FPixels: TScenePixels;
    FPixelWidth, FPixelHeight: Integer;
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

  { A bitmap that covers the triangles of meshes. Where it lets less than half through, there
    is nothing. }
  TSceneTexture = class(TSceneItem)
  private
    FPixels: TScenePixels;
    FPixelWidth, FPixelHeight: Integer;
    FHasHoles: Boolean;
    procedure SendTexture;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    { Takes a copy. A side longer than MaxPictureSide is halved until it fits. With
      UseAlpha the bitmap has 32 bits, and the upper ones tell what is not there. }
    procedure SetBitmap(Bitmap: TBitmap; UseAlpha: Boolean = False);
    property PixelWidth: Integer read FPixelWidth;
    property PixelHeight: Integer read FPixelHeight;
    property HasHoles: Boolean read FHasHoles;
  end;

  TSceneLightLayers = class;

  { Light from all around, as a picture of it tells }
  TSceneLight = class(TSceneItem)
  private
    FPicture: ILightPicture;
    FLayers: TSceneLightLayers;
    procedure SendTexture;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    destructor Destroy; override;
    procedure Clear; override;
    procedure SetPicture(const Picture: ILightPicture);
    property Picture: ILightPicture read FPicture;
  end;

  { Its layers, which are only sent when something takes that light }
  TSceneLightLayers = class(TSceneItem)
  private
    FPicture: ILightPicture;
    procedure SendTexture;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  end;

  { How lines look that are drawn by hand: small pictures of such lines, each for lines of
    about its length. There can be several for each length, which take turns. }
  TSceneStrokes = class(TSceneItem)
  private
    FCover: array of Byte;
    FLengths: array of Integer;
    FWidth, FHigh, FThick, FVariants: Integer;
    FLeast, FFull: Double;
    procedure SendTexture;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    const
      MostLengths = 8;
    { Lengths go up, and are in pixels, as Thick, which is how wide a line is with all that
      is white beside it. The pictures have High pixels from the top to the bottom. Lines
      that are shorter than Least are left out, and those that are shorter than Full are
      lighter. Both are parts of the diagonal of the picture. }
    procedure SetSize(const Lengths: array of Integer; Variants, Thick, High: Integer;
      Least: Double = 0; Full: Double = 0);
    { Black lines on white that go from the left to the right. Row counts the lengths. }
    procedure SetStroke(Row, Variant: Integer; Bitmap: TBitmap);
    procedure Clear; override;
    { Without a size there are no strokes. }
    function IsEmpty: Boolean;
  end;

  { How a mesh is drawn. NewLook has what DrawMesh does without one. }
  TSceneLook = record
    Place: TPlace3;
    { In place of the colors of the triangles, or clNone }
    Color: TColor;
    { For the back of the triangles, or clNone }
    BackColor: TColor;
    { Without its back a triangle is only seen from its front. }
    HasBack: Boolean;
    { Covers the color. Nil is none. }
    Texture: TSceneTexture;
    { From 0 to 1, on top of what the triangles have }
    Opacity: Single;
    { Triangles that one can see through shall not hide what comes later. }
    Hides: Boolean;
    { From 0 to 1, how much of the color goes away }
    Fade: Single;
    { Without it every side has just its color, and only shadows are darker. }
    Shaded: Boolean;
    { Softer light, which never makes a color brighter than it is, as on a photograph }
    Real: Boolean;
    { From 0 to 1, and only with Real: how much it is like metal, and how rough. Smooth
      things have a small bright spot, and rough ones a large weak one. Zero has none. }
    Metal, Rough: Single;
    { Without it there is only the light from the camera, as for a flat tree that always
      turns to it, which would stand in its own shadow. }
    InSun: Boolean;
    { Whether the shadows of other things are seen on it }
    Receives: Boolean;
    { Only the lines of a grid on the screen are there, as for things that are hidden }
    Net: Boolean;
  end;

  { Light that comes from far away in place of that from the camera }
  TSceneSun = record
    { To the sun, with the length 1. Below the ground there is no light. }
    Direction: TVector3;
    { From 0 to 1: what the sun adds to a face that looks to it, and what is there without }
    Light, Dark: Single;
    { Whether what is in front of a face takes its light }
    OnFaces: Boolean;
  end;

  { What is special at both ends of a line, in pixels. Zero is nothing. }
  TSceneEnds = record
    { How far it goes on }
    Extension: Single;
    { How much of it is thicker, when that is more than one pixel }
    Bold: Single;
    { Lines without a pattern look like these, or nil. Their width tells then how much wider
      they are than usual, and there is no thick part. }
    Strokes: TSceneStrokes;
    { Red, green or blue in place of its own color when it is parallel to that axis. The axes
      are those in EdgeAxes. }
    ByAxis: Boolean;
    { How thick lines are at the distance First, in pixels. They get thinner up to the middle
      between it and Last. Up to 1 is nothing. }
    NearWidth: Single;
    First, Last: Double;
    { Moves outlines away, by a part of their distance, so that a face at the same place
      hides the half of their width that is over it. Only with perspective. }
    Behind: Single;
    { Lines without a pattern are dotted, as for things that are hidden. }
    Dotted: Boolean;
  end;

  TSceneLetter = record
    { The code in Unicode }
    Code: LongWord;
    { Where it is in the sheet. The width is 0 when it has no picture, such as a space. }
    Left, Top, Width: Integer;
    { How far the next letter is, in pixels of the sheet }
    Step: Double;
  end;

  { Lines of text that lie flat in space, such as the names of the rooms in a plan. All of
    them have the same font. Both sides show them, one of them mirrored. }
  TSceneText = class(TSceneItem)
  private
    FFontName: string;
    FFontStyle: TFontStyles;
    { Sorted by their codes }
    FLetters: array of TSceneLetter;
    { Where the next letter goes in the sheet }
    FNextLeft, FNextTop: Integer;
    { How high a capital letter is, in pixels of the sheet, or 0 when that is not known yet }
    FCapHeight: Double;
    FVertices: array of TSceneTextVertex;
    function Font: TFontSpec;
    function FindLetter(Code: LongWord): Integer;
    procedure MeasureCapital;
    procedure SendTexture;
    procedure SetFontName(const Value: string);
    procedure SetFontStyle(Value: TFontStyles);
    procedure ForgetLetters;
  protected
    function VertexSize: Integer; override;
    function Data: Pointer; override;
    procedure DescribeVertex; override;
  public
    { One line that begins at Place. Across and Up are as long as a capital letter is high,
      so they also tell the direction and the size. }
    procedure AddText(const Place, Across, Up: TVector3; const Text: string; Color: TColor);
    { How long the line gets, when a capital letter is 1 high }
    function TextWidth(const Text: string): Double;
    { Can only change while there is no text. Empty for the font of the system. }
    property FontName: string read FFontName write SetFontName;
    property FontStyle: TFontStyles read FFontStyle write SetFontStyle;
  end;

  TSceneBackground = record
    { The sky at its highest point and at the horizon }
    SkyColor, HorizonColor: TColor;
    GroundColor: TColor;
    { From 0 to 1: how much of the horizon is in the ground where it ends }
    GroundHaze: Single;
    { Without it everything has the color of the ground. }
    ShowSky: Boolean;
  end;

  { What is far away goes over into one color. }
  TSceneFog = record
    Color: TColor;
    { How far from the eye it begins, and from where on nothing else is seen }
    First, Last: Double;
  end;

  { Faces get darker where others are near them on the side that one sees, such as in the
    corners of a room. }
  TSceneCorners = record
    { How near }
    Distance: Double;
    { From 0 to 1 }
    Strength: Single;
  end;

  { The sides of some planes that stay. More than these are not cut. }
  TSceneCuts = record
    Count: Integer;
    Points, Normals: array[0..3] of TVector3;
  end;

  { Where a program of the graphics card has its values }
  TSceneSpots = record
    Matrix, Place, Turn, Offset, Light, Back, Paint, Flip, Image, UsesImage, Fade, Size,
      Scale, View, Shaded, InSun, Ends, Surface, Close, ByAxis, Behind, Starts,
        Net, Dotted, Axes: Integer;
    Cuts: array[0..3] of Integer;
  end;

  { The picture that the sun sees, with how far away everything is }
  TSunMap = record
    Texture: Cardinal;
    Filled: Boolean;
    { From space to the picture: rows of a turn that also scales, around the middle }
    Rows: array[0..2] of TVector3;
    Center: TVector3;
    { The size of one of its pixels }
    Pixel: Double;
    { Where it begins and ends across, along the first two rows }
    Low, High: array[0..1] of Double;
  end;

  { Works while the OpenGL context that it was created in is the current one. That counts
    for freeing it, too. }
  TScenePainter = class
  private
    { The only corners that DrawItem draws, or nil for all }
    FFirsts, FCounts: TArray<Integer>;
    FCamera: TCamera3D;
    { An array, a buffer and a texture, or 0, for each item }
    FDead: array of Cardinal;
    FItems: TFPList;
    FPixelScale: Double;
    FSkyArray, FSkyProgram, FMeshProgram, FLineProgram, FPictureProgram,
      FTextProgram, FCastProgram, FGroundProgram, FBackdropProgram, FAroundProgram: Cardinal;
    FMeshSpots, FLineSpots, FCastSpots, FWalkSpots: TSceneSpots;
    FWalkProgram, FCornerProgram: Cardinal;
    { For the dark corners: where each pixel looks to and how far away it is, and then how
      dark it is. Their size can be smaller than that of the picture. }
    FWalkPictures: array[0..1] of Cardinal;
    FWalkBuffer, FWalkDepth: Cardinal;
    FWalkWidth, FWalkHeight: Integer;
    FWalking: Boolean;
    FCorners: TSceneCorners;
    { Where the program for lines has what it needs for strokes }
    FStrokeSpot, FLightSpot: Integer;
    FLengthSpots: array[0..TSceneStrokes.MostLengths - 1] of Integer;
    { Of everything, and then of what is seen where that one is too coarse, beginning with
      what is nearest }
    FMaps: array[0..NearMaps] of TSunMap;
    { The one that is being drawn }
    FMap: Integer;
    FShadowBuffer: Cardinal;
    FShadowSide: Integer;
    { Where the picture of the painter goes, while that of the sun is drawn }
    FTarget: Integer;
    FCasting: Boolean;
    { What is drawn beside the screen: with several colors for each pixel, and without them
      to be read. Each has a color, and the first one a depth. }
    FCanvas, FCanvasBuffers: array[0..1] of Cardinal;
    FCanvasDepth: Cardinal;
    FCanvasTarget: Integer;
    { What the picture of the sun was made of }
    FSun: TSceneSun;
    FSunBox: TBox3;
    FSunVersion: Integer;
    FWidth, FHeight: Integer;
    FFog: TSceneFog;
    FCuts: TSceneCuts;
    FEdgeAxes: TPlace3;
    procedure WalkMesh(Mesh: TSceneMesh; const Look: TSceneLook);
    { None of them without a size }
    function PrepareWalk(Width, Height: Integer): Boolean;
    procedure SendCorners(AProgram: Cardinal; Shown: Boolean);
    procedure CastMesh(Mesh: TSceneMesh; const Look: TSceneLook);
    procedure CullBack(const Look: TSceneLook);
    function CutsFront: Boolean;
    procedure KeepDepth;
    procedure PushBack(Amount: Single);
    procedure FitSun;
    procedure ForgetMaps;
    function FitNear(Index: Integer; out Map: TSunMap): Boolean;
    procedure BeginMap(Index: Integer);
    procedure Adopt(Item: TSceneItem);
    procedure PrepareImage(Texture: TSceneTexture);
    function PrepareStrokes(Strokes: TSceneStrokes): Boolean;
    procedure SendSun(AProgram: Cardinal; Lit: Boolean);
    procedure SendWays(AProgram: Cardinal; Around: Boolean = False);
    procedure CoverPicture;
    procedure FillPart(const Left, Top, Right, Bottom: Double);
    procedure DrawItem(Item: TSceneItem);
    procedure DrawStrips(Item: TSceneItem; const Place: TPlace3; Fade: Single;
      const Ends: TSceneEnds);
    procedure Forget(Item: TSceneItem);
    procedure FreeDead;
    procedure SendFog(AProgram: Cardinal);
    procedure SendMatrix(AProgram: Cardinal; Item: TSceneItem);
    { From says what the places in the program are relative to. }
    procedure SendCuts(const Spots: TSceneSpots; const From: TVector3);
    { What is behind the planes does not come into the picture. }
    procedure ClipCuts(Use: Boolean);
    procedure SendPlace(const Spots: TSceneSpots; Item: TSceneItem; const Place: TPlace3);
  public
    constructor Create;
    destructor Destroy; override;
    { Forgets everything on the graphics card, because the context is gone already }
    procedure Abandon;
    { Begins a picture. The size is in real pixels, of which PixelScale are one pixel of
      the camera. }
    procedure BeginPicture(Camera: TCamera3D; Width, Height: Integer; PixelScale: Double);
    { From here to EndCanvas pictures are drawn beside the screen, where they can have any
      size up to MaxPictureSide. False when the graphics card cannot do that. }
    function BeginCanvas(Width, Height: Integer): Boolean;
    { Copies what was drawn into Bitmap. Nil only ends it. }
    procedure EndCanvas(Bitmap: TBitmap);
    procedure DrawBackground(const Background: TSceneBackground);
    { BackColor is for the back of the triangles. clNone leaves them their own. Triangles
      that one can see through shall not hide what comes later: Hides is False for them. }
    procedure DrawMesh(Mesh: TSceneMesh; BackColor: TColor = clNone;
      Hides: Boolean = True); overload;
    procedure DrawMesh(Mesh: TSceneMesh; const Look: TSceneLook); overload;
    { Only some of it: Counts[I] corners from the corner Firsts[I] on, one after the other }
    procedure DrawMesh(Mesh: TSceneMesh; const Look: TSceneLook;
      const Firsts, Counts: TArray<Integer>); overload;
    { From here to the end of the picture the sun lights the meshes. True asks to draw all
      meshes that take its light now, up to EndShadows, which does not show them. False tells
      that the shadows of the last time are still right, because the sun, the box around
      everything and Version are the same, or that there are none. }
    function BeginShadows(const Sun: TSceneSun; const Box: TBox3; Version: Integer): Boolean;
    { The same light without any shadows }
    procedure LightBySun(const Sun: TSceneSun);
    { The same after EndShadows, as long as it returns True: once more for what is seen from
      near, where the shadows would be too coarse. }
    function BeginNearShadows: Boolean;
    procedure EndShadows;
    { Between BeginShadows and EndShadows: whether a ball can throw a shadow where it is
      looked for now. What cannot needs not be drawn. }
    function CanCast(const Center: TVector3; Radius: Double): Boolean;
    { Makes corners dark. After True all meshes have to be drawn, up to EndCorners, which
      does not show them. They get darker when they are drawn once more, up to the end of the
      picture. False when there is nothing to do or the graphics card cannot do it. }
    function BeginCorners(const Corners: TSceneCorners): Boolean;
    procedure EndCorners;
    { From here to EndCut meshes, lines and profiles are only drawn on the side of the plane
      that Normal goes to. There can be more of them at a time, which end in turn. A picture
      begins without a cut. }
    procedure BeginCut(const Point, Normal: TVector3);
    procedure EndCut;
    { All of them, to use them once more for what is drawn later }
    property Cuts: TSceneCuts read FCuts write FCuts;
    { For lines that are drawn with ByAxis. At first those of the world. }
    property EdgeAxes: TPlace3 read FEdgeAxes write FEdgeAxes;
    { From here to EndFog there is fog before meshes, lines, profiles, and the shadows on the
      ground. A picture begins without it. }
    procedure BeginFog(const Fog: TSceneFog);
    procedure EndFog;
    { Covers the picture with one that goes all around the camera: from left to right a whole
      turn, and from top to bottom half of one. Turn is in degrees, against the clock when
      seen from above. }
    procedure DrawAround(Texture: TSceneTexture; Turn: Double); overload;
    { The same for a picture of light. Power makes it brighter or darker. }
    procedure DrawAround(Light: TSceneLight; Turn, Power: Double); overload;
    { From here to the end of the picture such light falls on the meshes with a look that is
      Real, in place of that from the camera. What takes light of the sun gets both. }
    procedure LightAround(Light: TSceneLight; Turn, Power: Double);
    { Covers the picture with another one, before or behind all that is drawn later. Place is
      where it goes, from 0 to 1 beginning at the left and at the top. Width and Height tell
      how often it is there. }
    procedure DrawBackdrop(Texture: TSceneTexture; const Left, Top, Right, Bottom, Width,
      Height: Double; Opacity: Single);
    { Makes everything dark that is outside of the frame of the camera. With OnlyLine there
      is a thin red line around the frame instead, which goes with the photo in it. }
    procedure DrawFrame(OnlyLine: Boolean = False; Opacity: Single = 0.5);
    { The shadows on the ground, where Z is 0. Faces of a mesh in the same plane that are
      drawn later cover them. From above, what is drawn later below the ground is not seen
      through the shadows, and with Hides not at all. With a color for the ground the
      shadows cover what is behind them, else they only make it darker. }
    procedure DrawGroundShadows(Hides: Boolean = True; Ground: TColor = clNone);
    { OnTop draws the lines over everything that was drawn before. }
    procedure DrawLines(Lines: TSceneLines; OnTop: Boolean = False); overload;
    procedure DrawLines(Lines: TSceneLines; const Place: TPlace3; Fade: Single = 0); overload;
    procedure DrawLines(Lines: TSceneLines; const Place: TPlace3; Fade: Single;
      const Ends: TSceneEnds); overload;
    procedure DrawCurves(Curves: TSceneCurves; const Place: TPlace3; Fade: Single;
      const Ends: TSceneEnds);
    procedure DrawProfiles(Profiles: TSceneProfiles); overload;
    procedure DrawProfiles(Profiles: TSceneProfiles; const Place: TPlace3;
      Fade: Single = 0); overload;
    procedure DrawProfiles(Profiles: TSceneProfiles; const Place: TPlace3; Fade: Single;
      const Ends: TSceneEnds); overload;
    { Opacity goes from 0 to 1. Faces of a mesh in the same plane cover the picture. }
    procedure DrawPicture(Picture: TScenePicture; Opacity: Single = 1);
    { Faces of a mesh in the same plane that are drawn later cover the text. OnTop is as for
      lines. }
    procedure DrawText(Text: TSceneText; OnTop: Boolean = False);
    { Reads the picture as it is so far }
    procedure CopyTo(Bitmap: TBitmap);
    procedure EndPicture;
    property Camera: TCamera3D read FCamera;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    { So many pixels of the picture are one of the control. }
    property PixelScale: Double read FPixelScale;
  end;

function NewLook: TSceneLook;

const
  NoEnds: TSceneEnds = (Extension: 0; Bold: 0; Strokes: nil; ByAxis: False; NearWidth: 0;
    First: 0; Last: 0; Behind: 0; Dotted: False);

type
  TSceneFunctionFinder = function(Name: PAnsiChar): Pointer; cdecl;

var
  { Finds the functions of OpenGL in place of the library of the system, for tests }
  SceneFunctionFinder: TSceneFunctionFinder = nil;
  { Draws a letter in black in place of the VCL, for tests without fonts }
  SceneLetterDrawer: procedure(Bitmap: TBitmap; X, Baseline, Size: Double;
    const Letter: string) = nil;

implementation

uses
  dynlibs;

const
{$ifdef DARWIN}
  LibraryName = '/System/Library/Frameworks/OpenGL.framework/OpenGL';
{$else}
{$ifdef WINDOWS}
  LibraryName = 'opengl32.dll';
{$else}
  LibraryName = 'libGL.so.1';
{$endif}
{$endif}

  GL_TRIANGLES = $0004;
  GL_LEQUAL = $0203;
  GL_SRC_ALPHA = $0302;
  GL_ONE_MINUS_SRC_ALPHA = $0303;
  GL_ONE = 1;
  GL_CLIP_DISTANCE0 = $3000;
  GL_CULL_FACE = $0B44;
  GL_FRONT = $0404;
  GL_BACK = $0405;
  GL_DEPTH_TEST = $0B71;
  GL_BLEND = $0BE2;
  GL_PACK_ALIGNMENT = $0D05;
  GL_UNSIGNED_BYTE = $1401;
  GL_SHORT = $1402;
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
  GL_TEXTURE2 = $84C2;
  GL_TEXTURE1 = $84C1;
  GL_TEXTURE3 = $84C3;
  GL_TEXTURE7 = $84C7;
  GL_TEXTURE8 = $84C8;
  GL_TEXTURE_2D_ARRAY = $8C1A;
  GL_TEXTURE_MAX_LEVEL = $813D;
  GL_RGB = $1907;
  GL_RGB9_E5 = $8C3D;
  GL_UNSIGNED_INT_5_9_9_9_REV = $8C3E;
  GL_RGB16F = $881B;
  GL_RGBA = $1908;
  GL_RGBA32F = $8814;
  GL_RG32F = $8230;
  GL_RG = $8227;
  GL_NONE = 0;
  GL_DEPTH_CLAMP = $864F;
  GL_DRAW_FRAMEBUFFER_BINDING = $8CA6;
  GL_FRAMEBUFFER = $8D40;
  GL_DEPTH_ATTACHMENT = $8D00;
  GL_FRAMEBUFFER_COMPLETE = $8CD5;
  GL_RENDERBUFFER = $8D41;
  GL_COLOR_ATTACHMENT0 = $8CE0;
  GL_READ_FRAMEBUFFER = $8CA8;
  GL_DRAW_FRAMEBUFFER = $8CA9;
  GL_NEAREST = $2600;
  GL_MAX_SAMPLES = $8D57;
  GL_DEPTH_COMPONENT = $1902;
  GL_DEPTH_COMPONENT24 = $81A6;
  GL_UNSIGNED_INT = $1405;
  GL_MAX_TEXTURE_SIZE = $0D33;
  GL_TEXTURE_COMPARE_MODE = $884C;
  GL_TEXTURE_COMPARE_FUNC = $884D;
  GL_COMPARE_REF_TO_TEXTURE = $884E;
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
  GL_REPEAT = $2901;
  GL_RGBA8 = $8058;
  GL_RED = $1903;
  GL_R8 = $8229;
  GL_UNPACK_ALIGNMENT = $0CF5;
  GL_COLOR_BUFFER_BIT = $4000;
  GL_DEPTH_BUFFER_BIT = $0100;

var
  glEnable, glDisable, glDepthFunc, glCullFace, glDrawBuffer, glReadBuffer:
    procedure(Value: Cardinal); cdecl;
  glGenFramebuffers, glDeleteFramebuffers: procedure(Count: Integer; Names: PCardinal); cdecl;
  glBindFramebuffer: procedure(Target, Name: Cardinal); cdecl;
  glFramebufferTexture2D: procedure(Target, Attachment, Kind, Name: Cardinal;
    Level: Integer); cdecl;
  glCheckFramebufferStatus: function(Target: Cardinal): Cardinal; cdecl;
  glGenRenderbuffers, glDeleteRenderbuffers: procedure(Count: Integer;
    Names: PCardinal); cdecl;
  glBindRenderbuffer: procedure(Target, Name: Cardinal); cdecl;
  glRenderbufferStorageMultisample: procedure(Target: Cardinal; Samples: Integer;
    Format: Cardinal; W, H: Integer); cdecl;
  glFramebufferRenderbuffer: procedure(Target, Attachment, Kind, Name: Cardinal); cdecl;
  glBlitFramebuffer: procedure(X1, Y1, X2, Y2, ToX1, ToY1, ToX2, ToY2: Integer;
    Mask, Filter: Cardinal); cdecl;
  glDepthMask: procedure(Value: Byte); cdecl;
  glClear: procedure(Mask: Cardinal); cdecl;
  glClearColor: procedure(R, G, B, A: Single); cdecl;
  glViewport: procedure(X, Y, W, H: Integer); cdecl;
  glBlendFuncSeparate: procedure(A, B, C, D: Cardinal); cdecl;
  glPolygonOffset: procedure(Factor, Units: Single); cdecl;
  glPixelStorei: procedure(Name: Cardinal; Value: Integer); cdecl;
  glReadPixels: procedure(X, Y, W, H: Integer; Format, Kind: Cardinal; Data: Pointer); cdecl;
  glDrawArrays: procedure(Mode: Cardinal; First, Count: Integer); cdecl;
  glMultiDrawArrays: procedure(Mode: Cardinal; Firsts, Counts: PInteger; Parts: Integer); cdecl;
  glGenVertexArrays, glGenBuffers, glDeleteVertexArrays, glDeleteBuffers:
    procedure(Count: Integer; Names: PCardinal); cdecl;
  glGenTextures, glDeleteTextures: procedure(Count: Integer; Names: PCardinal); cdecl;
  glActiveTexture, glGenerateMipmap: procedure(Value: Cardinal); cdecl;
  glBindTexture: procedure(Target, Name: Cardinal); cdecl;
  glTexParameteri: procedure(Target, Name: Cardinal; Value: Integer); cdecl;
  glTexImage2D: procedure(Target: Cardinal; Level, Inside, W, H, Border: Integer;
    Format, Kind: Cardinal; Data: Pointer); cdecl;
  glTexImage3D: procedure(Target: Cardinal; Level, Inside, W, H, Layers, Border: Integer;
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
  glUniformMatrix3fv, glUniformMatrix4fv: procedure(Place, Count: Integer; Transpose: Byte; Data: PSingle); cdecl;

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
  { In a parallel projection all places look the same way, and the sky has one color. When
    that is along the ground, the height decides. Far away the ground goes over into the
    horizon by as much as haze tells. The numbers are those of SketchUp. }
  SkyFragment =
    '#version 150'#10 +
    'uniform vec3 sky, horizon, ground;'#10 +
    'uniform float parallel, haze;'#10 +
    'in vec3 way;'#10 +
    'in float level;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  float up = normalize(way).z;'#10 +
    '  if (parallel > 0.5 && abs(up) < 0.0001) up = level > 0.0 ? 0.0001 : -0.0001;'#10 +
    '  float high = parallel > 0.5 ? 1.0 : smoothstep(0.0, 0.3, up);'#10 +
    '  float far = parallel > 0.5 ? 0.0 : haze / (1.0 - 52.0 * min(up, 0.0));'#10 +
    '  color = vec4(up > 0.0 ? mix(horizon, sky, high) : mix(ground, horizon, far), 1.0);'#10 +
    '}';

  { A picture all around the camera. The red axis goes to the middle of it, and from there it
    goes on clockwise when seen from above. Half of its height is the horizon. With power
    it tells how much light there is, and the brightest light is still not quite white. }
  AroundFragment =
    '#version 150'#10 +
    'uniform sampler2D image;'#10 +
    'uniform float turn, power;'#10 +
    'in vec3 way;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  vec3 go = normalize(way);'#10 +
    '  float edge = 0.5 / float(textureSize(image, 0).y);'#10 +
    '  vec2 at = vec2(turn + 0.5, acos(clamp(go.z, -1.0, 1.0)) / 3.14159265);'#10 +
    '  if (abs(go.z) < 0.999999) at.x -= atan(go.y, go.x) / 6.2831853;'#10 +
    '  vec3 found = textureLod(image, vec2(at.x, clamp(at.y, edge, 1.0 - edge)), 0.0).rgb;'#10 +
    '  if (power > 0.0) {'#10 +
    '    found *= power;'#10 +
    '    found = pow(found / (1.0 + found), vec3(1.0 / 2.2));'#10 +
    '  }'#10 +
    '  color = vec4(found, 1.0);'#10 +
    '}';

  MeshVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform vec4 cut[4];'#10 +
    'out float gl_ClipDistance[4];'#10 +
    'uniform mat3 place, turn;'#10 +
    'uniform vec3 offset;'#10 +
    'in vec3 position, normal;'#10 +
    'in vec4 paint;'#10 +
    'in vec3 spot;'#10 +
    'out vec3 across;'#10 +
    'out vec4 tint;'#10 +
    'out vec3 at, seen;'#10 +
    'void main() {'#10 +
    '  across = turn * normal;'#10 +
    '  tint = paint;'#10 +
    '  at = spot;'#10 +
    '  seen = place * position + offset;'#10 +
    '  for (int i = 0; i < 4; i++) gl_ClipDistance[i] = dot(cut[i], vec4(seen, 1.0));'#10 +
    '  gl_Position = matrix * vec4(seen, 1.0);'#10 +
    '}';
  { How much of the fog is before a place, which is given relative to the camera. The
    numbers in mist are where it begins, one by its depth, and 1 when there is any. }
  FogPart =
    'uniform vec3 mist, mistColor;'#10 +
    'float fogAt(vec3 p) {'#10 +
    '  return mist.z * clamp((length(p) - mist.x) * mist.y, 0.0, 1.0);'#10 +
    '}'#10;
  { How much light of the sun gets to a place, which is given relative to the camera. A
    little nearer to the sun than the face itself, so that it does not lie in its own
    shadow. There are up to four maps with more detail for what is seen from near. }
  SunPart =
    'uniform mat3 toMap, toNear[4];'#10 +
    'uniform vec3 mapOffset, nearOffset[4], sun;'#10 +
    'uniform vec4 sunny;'#10 +
    'uniform float mapPixel, nearPixel[4];'#10 +
    'uniform sampler2DShadow map, near0, near1, near2, near3;'#10 +
    'bool isIn(vec3 m) {'#10 +
    '  return all(greaterThan(m.xy, vec2(0.001))) && all(lessThan(m.xy, vec2(0.999)));'#10 +
    '}'#10 +
    { An edge would be as wide as two pixels of the map. When those are larger than the ones
      of the picture, it gets steeper around its middle. }
    'float litIn(sampler2DShadow map, vec3 m, float sharp) {'#10 +
    '  m.z = clamp(m.z, 0.0, 1.0);'#10 +
    '  vec2 step = 0.5 / vec2(textureSize(map, 0));'#10 +
    '  float lit = (texture(map, m + vec3(step.x, step.y, 0.0)) +'#10 +
    '    texture(map, m + vec3(-step.x, step.y, 0.0)) +'#10 +
    '    texture(map, m + vec3(step.x, -step.y, 0.0)) +'#10 +
    '    texture(map, m + vec3(-step.x, -step.y, 0.0))) * 0.25;'#10 +
    '  return clamp((lit - 0.5) * clamp(sharp * 1.7, 1.0, 3.0) + 0.5, 0.0, 1.0);'#10 +
    '}'#10 +
    'float sunAt(vec3 p, vec3 normal) {'#10 +
    '  if (sunny.w < 0.5) return 1.0;'#10 +
    '  vec3 off = normal * (2.0 - max(dot(normal, sun), 0.0)) + sun;'#10 +
    '  float fine = max(min(length(dFdx(p)), length(dFdy(p))), 1e-6);'#10 +
    '  vec3 m;'#10 +
    '  for (int i = 0; i < 4; i++) {'#10 +
    '    if (nearPixel[i] <= 0.0) continue;'#10 +
    '    m = toNear[i] * (p + nearOffset[i] + off * nearPixel[i]) * 0.5 + 0.5;'#10 +
    '    if (!isIn(m)) continue;'#10 +
    '    float sharp = nearPixel[i] / fine;'#10 +
    '    if (i == 0) return litIn(near0, m, sharp);'#10 +
    '    if (i == 1) return litIn(near1, m, sharp);'#10 +
    '    return i == 2 ? litIn(near2, m, sharp) : litIn(near3, m, sharp);'#10 +
    '  }'#10 +
    '  m = toMap * (p + mapOffset + off * mapPixel) * 0.5 + 0.5;'#10 +
    '  return isIn(m) ? litIn(map, m, mapPixel / fine) : 1.0;'#10 +
    '}'#10;
  { Where a place in the picture with the distances is in space, relative to the camera.
    The numbers in corner are how near things make each other darker, how much, 1 when all
    rays go the same way, and 1 when there is such a picture. }
  WalkPart =
    'uniform sampler2D around;'#10 +
    'uniform mat3 lens;'#10 +
    'uniform vec3 ahead;'#10 +
    'uniform vec4 corner;'#10 +
    'vec3 placeOf(vec2 p, float far) {'#10 +
    '  vec3 way = lens * vec3(p, 1.0);'#10 +
    '  return corner.z > 0.5 ? way + ahead * far : way * far;'#10 +
    '}'#10;
  { Sixteen neighbors have looked around in different directions, so all of them count that
    lie in the plane of the face. }
  CornerPart =
    'uniform vec2 shrink;'#10 +
    'float darkAt(vec3 p, vec3 normal) {'#10 +
    '  if (corner.w < 0.5) return 0.0;'#10 +
    '  ivec2 first = ivec2(floor(gl_FragCoord.xy * shrink - 1.5));'#10 +
    '  ivec2 last = textureSize(around, 0) - 1;'#10 +
    '  float far = corner.z > 0.5 ? 1.0 : dot(p, ahead);'#10 +
    '  float room = 3.0 * far * length(lens[1]) + corner.x * 0.02;'#10 +
    '  float sum = 0.0, count = 0.0;'#10 +
    '  for (int i = 0; i < 16; i++) {'#10 +
    '    ivec2 spot = clamp(first + ivec2(i & 3, i >> 2), ivec2(0), last);'#10 +
    '    vec2 found = texelFetch(around, spot, 0).rg;'#10 +
    '    if (found.g > 1e20) continue;'#10 +
    '    float off = abs(dot(placeOf(vec2(spot) + 0.5, found.g) - p, normal));'#10 +
    '    float part = max(1.0 - off / room, 0.0);'#10 +
    '    sum += found.r * part;'#10 +
    '    count += part;'#10 +
    '  }'#10 +
    '  return count > 0.0 ? sum / count : 0.0;'#10 +
    '}'#10;
  { Light from all around. The numbers in glow are how much of it there is, or 0 when there
    is none, how far it is turned, and 1 when all rays go the same way, as gaze does. Each
    layer of levels is such a picture: what a white face gets, how much of the light around
    it a mirror gives back, and what mirrors show that are 0.1, 0.25, 0.5, 0.75 and 1 rough.
    A smooth one shows the picture itself. This is how SketchUp does it, too. }
  GlowPart =
    'uniform sampler2DArray levels;'#10 +
    'uniform sampler2D glowing;'#10 +
    'uniform vec3 glow, gaze;'#10 +
    'vec2 glowAt(vec3 way) {'#10 +
    '  float side = abs(way.z) < 0.999999 ? atan(way.y, way.x) / 6.2831853 : 0.0;'#10 +
    '  return vec2(glow.y + 0.5 - side, acos(clamp(way.z, -1.0, 1.0)) / 3.14159265);'#10 +
    '}'#10 +
    'vec3 mirroredAt(vec3 way, float rough, float fine) {'#10 +
    '  vec2 spot = glowAt(way);'#10 +
    '  float edge = 0.5 / float(textureSize(glowing, 0).y);'#10 +
    '  float place = rough < 0.1 ? rough * 10.0 : rough < 0.25 ? 1.0 + (rough - 0.1) / 0.15 :'#10 +
    '    1.0 + rough * 4.0;'#10 +
    '  int first = int(min(floor(place), 4.0));'#10 +
    '  vec3 coarse = textureLod(levels, vec3(spot, float(first + 2)), 0.0).rgb;'#10 +
    '  vec3 sharp = first > 0 ? textureLod(levels, vec3(spot, float(first + 1)), 0.0).rgb :'#10 +
    '    textureLod(glowing, vec2(spot.x, clamp(spot.y, edge, 1.0 - edge)),'#10 +
    '      log2(max(fine * float(textureSize(glowing, 0).y) / 3.14159265, 1.0))).rgb * 0.94;'#10 +
    '  return mix(sharp, coarse, place - float(first));'#10 +
    '}'#10 +
    'vec3 glowOn(vec3 c, vec3 normal, vec3 eye, vec2 surface, float fine) {'#10 +
    '  float level = max(dot(normal, eye), 0.0);'#10 +
    '  vec3 straight = mix(vec3(0.035), c, surface.x);'#10 +
    '  vec3 mirrored = straight + (max(vec3(1.0 - surface.y), straight) - straight) *'#10 +
    '    pow(1.0 - level, 5.0);'#10 +
    '  vec2 parts = textureLod(levels, vec3(clamp(level, 0.002, 0.998), surface.y, 1.0), 0.0).rg;'#10 +
    '  vec3 all = textureLod(levels, vec3(glowAt(normal), 0.0), 0.0).rgb;'#10 +
    '  return ((1.0 - mirrored) * (1.0 - surface.x) * c * all +'#10 +
    '    mirroredAt(reflect(-eye, normal), surface.y, fine) *'#10 +
    '    (mirrored * parts.x + parts.y)) * glow.x;'#10 +
    '}'#10;
  { Light that comes from beside the camera, so that no side is dark. The colors in paint and
    back count as much as their alpha tells. The numbers in sunny are 1 with a sun, what it
    adds, what is there without it, and 1 when things throw shadows. The sun can make a color
    brighter than it is, but not a picture. No shadow falls on what one can see through.
    With 2 in shaded the light is added up as it is in nature, where half as much of it is
    much more than half the number of a color. The sun has less effect on bright colors
    then. With light from all around only what the sun adds comes on top of that, and shadows
    take a part of both. All these numbers are measured in pictures of SketchUp. }
  MeshFragment =
    '#version 150'#10 + SunPart + FogPart + WalkPart + CornerPart + GlowPart +
    'uniform vec3 light;'#10 +
    'uniform vec4 paint, back;'#10 +
    'uniform vec2 fade, surface;'#10 +
    'uniform float flip, usesImage, shaded, inSun, net;'#10 +
    'uniform sampler2D image;'#10 +
    'in vec3 across, at, seen;'#10 +
    'in vec4 tint;'#10 +
    'out vec4 color;'#10 +
    'vec3 toEye() { return glow.z > 0.5 ? -gaze : -normalize(seen); }'#10 +
    'float shineOf(vec3 normal, vec3 from, float rough) {'#10 +
    '  float a = pow(rough, 4.0);'#10 +
    '  float middle = max(dot(normal, normalize(from + toEye())), 0.0);'#10 +
    '  float d = middle * middle * (a - 1.0) + 1.0;'#10 +
    '  float k = (rough + 1.0) * (rough + 1.0) / 8.0;'#10 +
    '  float lit = max(dot(normal, from), 0.0);'#10 +
    '  float open = (lit * (1.0 - k) + k) * (max(dot(normal, toEye()), 0.0) * (1.0 - k) + k);'#10 +
    '  return 0.25 * a / (d * d) * lit / open;'#10 +
    '}'#10 +
    { Power is the light from everywhere and that from one direction. }
    'vec3 realLight(vec3 c, vec3 normal, vec3 from, vec2 power) {'#10 +
    '  c = pow(c, vec3(2.2));'#10 +
    '  float level = max(dot(normal, from), 0.0);'#10 +
    '  vec3 mirrored = mix(vec3(0.04), c, surface.x);'#10 +
    '  vec3 sum = c * (power.x + power.y * (1.0 - surface.x) * (1.0 - mirrored) * level);'#10 +
    '  if (surface.y > 0.01 && level > 0.0) {'#10 +
    '    sum += mirrored * power.y * shineOf(normal, from, surface.y);'#10 +
    '  } else if (surface.x <= 0.0 && surface.y <= 0.0) sum += 0.0035 + 0.0025 * level;'#10 +
    '  return sum;'#10 +
    '}'#10 +
    { What the sun adds to light from all around }
    'vec3 sunOn(vec3 c, vec3 normal, vec2 rough) {'#10 +
    '  float level = max(dot(normal, sun), 0.0);'#10 +
    '  vec3 mirrored = mix(vec3(0.035), c, rough.x);'#10 +
    '  float shine = level > 0.0 && rough.y > 0.01 ? shineOf(normal, sun, rough.y) : 0.0;'#10 +
    '  return (c * (1.0 - rough.x) * (1.0 - mirrored) * level + mirrored * shine) *'#10 +
    '    sunny.y * 1.05;'#10 +
    '}'#10 +
    'void main() {'#10 +
    '  if (net > 0.0) {'#10 +
    '    vec2 cell = mod(gl_FragCoord.xy / net + vec2(3.0, 2.0), 8.0);'#10 +
    '    if (cell.x >= 1.0 && cell.y >= 1.0) discard;'#10 +
    '  }'#10 +
    '  bool front = gl_FrontFacing != (flip > 0.5);'#10 +
    '  vec4 base = vec4(mix(tint.rgb, paint.rgb, paint.a), tint.a * fade.y);'#10 +
    '  if (!front) base.rgb = mix(base.rgb, back.rgb, back.a);'#10 +
    '  if (usesImage > 0.5) {'#10 +
    '    vec4 found = texture(image, vec2(at.x, -at.y) / at.z);'#10 +
    '    if (found.a < 0.5) discard;'#10 +
    '    base.rgb = found.rgb;'#10 +
    '  }'#10 +
    { White before the light falls on it, as SketchUp does it }
    '  base.rgb = mix(base.rgb, vec3(1.0), fade.x);'#10 +
    { A round surface can turn away from the light before its face does. }
    '  vec3 normal = normalize(gl_FrontFacing ? across : -across);'#10 +
    '  vec3 shown = reflect(-toEye(), normal);'#10 +
    '  float fine = max(length(dFdx(shown)), length(dFdy(shown)));'#10 +
    '  float level = max(dot(normal, light), 0.0);'#10 +
    '  float shade = shaded > 0.5 ? 0.4 + 0.8 * level : 1.0;'#10 +
    '  vec3 real = realLight(base.rgb, normal, light, vec2(0.2, 0.81));'#10 +
    '  float realPart = 1.0;'#10 +
    '  if (sunny.x > 0.5 && inSun > 0.5) {'#10 +
    '    float sunlight = max(dot(normal, sun), 0.0);'#10 +
    '    real = realLight(base.rgb, normal, sun,'#10 +
    '      vec2(sunny.z, sunny.y * (1.07 - 0.36 * sunny.z)));'#10 +
    '    real /= 1.0 + pow(base.rgb, vec3(2.2)) * 0.65 * (sunny.y + sunny.z - 1.0);'#10 +
    '    if (sunny.w > 0.5) realPart = min(sunlight * 8.0, 1.0);'#10 +
    '    if (sunlight > 0.0 && sunny.y > 0.0 && base.a > 0.99 && inSun < 1.5) {'#10 +
    '      float part = sunAt(seen, normal);'#10 +
    '      sunlight *= part;'#10 +
    '      realPart *= part;'#10 +
    '    }'#10 +
    '    if (shaded > 0.5) shade = sunny.z + 0.2 + sunny.y * sunlight;'#10 +
    '    else shade = mix(0.2 + 0.8 * sunny.z, 1.0, min(sunlight * 8.0, 1.0));'#10 +
    '  }'#10 +
    '  if (usesImage > 0.5) shade = min(shade, 1.0);'#10 +
    '  vec3 lit = min(base.rgb * shade, vec3(1.0));'#10 +
    '  if (shaded > 1.5 && glow.x > 0.0) {'#10 +
    { What has no roughness of its own is as rough as can be. }
    '    vec2 rough = vec2(surface.x, surface.y > 0.0 ? surface.y : 1.0);'#10 +
    '    vec3 c = pow(base.rgb, vec3(2.2));'#10 +
    '    real = glowOn(c, normal, toEye(), rough, fine);'#10 +
    '    if (sunny.x > 0.5 && inSun > 0.5) {'#10 +
    '      if (sunny.w > 0.5) real *= mix(sunny.z + 0.2, 1.0, realPart);'#10 +
    '      real += sunOn(c, normal, rough) * (sunny.w > 0.5 ? realPart : 1.0);'#10 +
    '    }'#10 +
    '    lit = pow(real, vec3(1.0 / 2.2));'#10 +
    '  } else if (shaded > 1.5) lit = mix(lit, pow(real, vec3(1.0 / 2.2)), realPart);'#10 +
    '  if (base.a > 0.99) lit *= 1.0 - darkAt(seen, normalize(across));'#10 +
    '  lit = min(lit, vec3(1.0));'#10 +
    '  color = vec4(mix(lit, mistColor, fogAt(seen)), base.a);'#10 +
    '}';

  { Where faces look to, on the side that one sees, and how far away they are }
  WalkFragment =
    '#version 150'#10 +
    'uniform vec3 ahead;'#10 +
    'uniform float usesImage, parallel;'#10 +
    'uniform sampler2D image;'#10 +
    'in vec3 across, at, seen;'#10 +
    'out vec4 found;'#10 +
    'void main() {'#10 +
    '  if (usesImage > 0.5 && texture(image, vec2(at.x, -at.y) / at.z).a < 0.5) discard;'#10 +
    '  vec3 normal = normalize(across);'#10 +
    '  if (dot(normal, parallel > 0.5 ? ahead : seen) > 0.0) normal = -normal;'#10 +
    '  found = vec4(normal, dot(seen, ahead));'#10 +
    '}';
  { Looks for what is near, in eight directions that are different for each of 16 pixels.
    The numbers are fitted to pictures of SketchUp. }
  CornerFragment =
    '#version 150'#10 + WalkPart +
    'out vec2 dark;'#10 +
    'void main() {'#10 +
    '  ivec2 here = ivec2(gl_FragCoord.xy);'#10 +
    '  ivec2 last = textureSize(around, 0) - 1;'#10 +
    '  vec4 me = texelFetch(around, here, 0);'#10 +
    '  dark = vec2(0.0, me.w);'#10 +
    '  if (me.w > 1e20) return;'#10 +
    '  vec3 p = placeOf(gl_FragCoord.xy, me.w);'#10 +
    '  float reach = corner.x / (length(lens[1]) * (corner.z > 0.5 ? 1.0 : me.w));'#10 +
    '  int cell = (here.x & 3) + (here.y & 3) * 4;'#10 +
    '  float turn = (float(cell) + 0.5) / 16.0;'#10 +
    '  float jump = (float((cell * 7 + 3) & 15) + 0.5) / 16.0;'#10 +
    '  float sum = 0.0;'#10 +
    '  for (int i = 0; i < 8; i++) {'#10 +
    '    float angle = (float(i) + turn) * 0.7853982;'#10 +
    '    vec2 way = vec2(cos(angle), sin(angle)) * reach;'#10 +
    '    for (int j = 0; j < 4; j++) {'#10 +
    '      ivec2 spot = ivec2(floor(gl_FragCoord.xy + way * pow((float(j) + jump) / 4.0, 1.5)));'#10 +
    '      if (any(lessThan(spot, ivec2(0))) || any(greaterThan(spot, last))) continue;'#10 +
    '      float far = texelFetch(around, spot, 0).w;'#10 +
    '      if (far > 1e20) continue;'#10 +
    '      vec3 to = placeOf(vec2(spot) + 0.5, far) - p;'#10 +
    '      float span = max(length(to), 1e-6);'#10 +
    '      float near = 1.0 - span * span / (corner.x * corner.x);'#10 +
    '      if (near > 0.0) sum += max(dot(me.xyz, to) / span - 0.1, 0.0) * near;'#10 +
    '    }'#10 +
    '  }'#10 +
    '  dark.r = min(1.1 * (1.0 - exp(-3.3 * sum / 32.0)), 1.0) * corner.y;'#10 +
    '}';

  { What the sun sees. Only the distance is kept. }
  CastVertex =
    '#version 150'#10 +
    'uniform mat3 place, toMap;'#10 +
    'uniform vec3 offset;'#10 +
    'uniform vec4 cut[4];'#10 +
    'out float gl_ClipDistance[4];'#10 +
    'in vec3 position;'#10 +
    'in vec3 spot;'#10 +
    'out vec3 at;'#10 +
    'void main() {'#10 +
    '  at = spot;'#10 +
    '  for (int i = 0; i < 4; i++)'#10 +
    '    gl_ClipDistance[i] = dot(cut[i], vec4(place * position + offset, 1.0));'#10 +
    '  gl_Position = vec4(toMap * (place * position + offset), 1.0);'#10 +
    '}';
  CastFragment =
    '#version 150'#10 +
    'uniform float usesImage;'#10 +
    'uniform sampler2D image;'#10 +
    'in vec3 at;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  if (usesImage > 0.5 && texture(image, vec2(at.x, -at.y) / at.z).a < 0.5) discard;'#10 +
    '  color = vec4(1.0);'#10 +
    '}';

  { A rectangle on the ground: its corners are x1, y1, x2 and y2 }
  GroundVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform vec3 eye;'#10 +
    'uniform vec4 corners;'#10 +
    'out vec3 seen;'#10 +
    'void main() {'#10 +
    '  int n = gl_VertexID;'#10 +
    '  float x = n == 1 || n == 2 || n == 4 ? corners.z : corners.x;'#10 +
    '  float y = n == 2 || n == 4 || n == 5 ? corners.w : corners.y;'#10 +
    '  seen = vec3(x, y, 0.0) - eye;'#10 +
    '  gl_Position = matrix * vec4(seen, 1.0);'#10 +
    '}';
  GroundFragment =
    '#version 150'#10 + SunPart + FogPart +
    'uniform float hides, plain;'#10 +
    'uniform vec3 ground;'#10 +
    'in vec3 seen;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  float shade = 1.0 - sunAt(seen, vec3(0.0, 0.0, 1.0));'#10 +
    '  float dark = (1.0 - sunny.z) * 0.8;'#10 +
    '  if (hides < 0.5 && shade * dark <= 0.0) discard;'#10 +
    '  color = plain > 0.5 ? vec4(ground * (1.0 - dark), shade) :'#10 +
    '    vec4(0.0, 0.0, 0.0, shade * dark);'#10 +
    '  color.a *= 1.0 - fogAt(seen);'#10 +
    '}';

  { A picture on the screen. Its corners go from 0 to 1, from the left and from the top. }
  BackdropVertex =
    '#version 150'#10 +
    'uniform vec4 corners;'#10 +
    'uniform vec2 times;'#10 +
    'out vec2 spot;'#10 +
    'void main() {'#10 +
    '  int n = gl_VertexID;'#10 +
    '  vec2 at = vec2(n == 1 || n == 2 || n == 4, n == 2 || n == 4 || n == 5);'#10 +
    '  spot = at * times;'#10 +
    '  vec2 p = mix(corners.xy, corners.zw, at);'#10 +
    '  gl_Position = vec4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);'#10 +
    '}';
  BackdropFragment =
    '#version 150'#10 +
    'uniform sampler2D image;'#10 +
    'uniform float opacity;'#10 +
    'uniform vec4 plain;'#10 +
    'in vec2 spot;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  vec4 found = plain.a > 0.5 ? plain : texture(image, spot);'#10 +
    '  color = vec4(found.rgb, found.a * opacity);'#10 +
    '}';

  { Cards draw lines only one pixel wide, so each one becomes a strip. The part behind the
    camera is cut off first, because it has no place in the picture. Lines that are always
    seen have no normals. The last number of view is 1 when all rays go the same way. The
    numbers in ends are in pixels: how far the line goes on after its ends, how much of it
    is drawn when that is not all, but at most a third, and how much wider. The last one
    tells at which end. Those with a negative width are parts of curves.
    With starts at 1 the picture starts somewhere, also when all rays go the same way.
    Those in close are the distance where near lines are thickest, one by how far it is to
    where all are thin, and how thick. Its middle tells how thick a line is. }
  LineVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform mat3 place, turn, axes;'#10 +
    'uniform vec3 offset;'#10 +
    'uniform vec4 view, cut[4], ends;'#10 +
    'uniform vec2 size;'#10 +
    'uniform vec3 close;'#10 +
    'uniform float scale, byAxis, behind, starts, dotted;'#10 +
    'in vec3 first, second;'#10 +
    'in vec4 shape;'#10 +
    'in vec4 paint;'#10 +
    'in vec4 beside1;'#10 +
    'in vec3 beside2;'#10 +
    'in vec4 middle, run;'#10 +
    'uniform vec4 stroke;'#10 +
    'uniform vec2 light;'#10 +
    'uniform float lengths[8];'#10 +
    'out vec4 tint;'#10 +
    'out vec3 seen;'#10 +
    'noperspective out float along;'#10 +
    'noperspective out vec2 spot;'#10 +
    'flat out vec4 cell;'#10 +
    'flat out float pattern;'#10 +
    'void main() {'#10 +
    '  vec3 sa = place * first + offset, sb = place * second + offset;'#10 +
    '  vec4 a = matrix * vec4(sa, 1.0);'#10 +
    '  vec4 b = matrix * vec4(sb, 1.0);'#10 +
    '  float da = 1.0, db = 1.0;'#10 +
    '  if (starts > 0.5) { da = a.z + a.w; db = b.z + b.w; }'#10 +
    '  tint = paint;'#10 +
    '  pattern = shape.w < 0.5 ? dotted : shape.w;'#10 +
    '  along = 0.0;'#10 +
    '  spot = vec2(0.0);'#10 +
    '  cell = vec4(0.0);'#10 +
    '  float wide = abs(shape.z);'#10 +
    '  vec2 tips = shape.z < 0.0 ? vec2(0.0) : ends.xy;'#10 +
    '  if (byAxis > 0.5) {'#10 +
    '    vec3 go = abs((place * (second - first)) * axes);'#10 +
    '    float room = 0.02 + 5e-6 * length(go);'#10 +
    '    if (max(go.y, go.z) < room) tint.rgb = vec3(1.0, 0.0, 0.0);'#10 +
    '    else if (max(go.x, go.z) < room) tint.rgb = vec3(0.0, 1.0, 0.0);'#10 +
    '    else if (max(go.x, go.y) < room) tint.rgb = vec3(0.0, 0.0, 1.0);'#10 +
    '  }'#10 +
    '  gl_Position = vec4(2.0, 2.0, 2.0, 1.0);'#10 +
    '  if (da <= 0.0 && db <= 0.0) return;'#10 +
    '  if (ends.y > 0.0 && shape.z < 0.0) return;'#10 +
    '  if (beside1.xyz != vec3(0.0)) {'#10 +
    '    vec3 eye = mix(place * first + offset, view.xyz, view.w);'#10 +
    '    eye = normalize(eye);'#10 +
    '    float d1 = dot(normalize(turn * beside1.xyz), eye);'#10 +
    '    float d2 = dot(normalize(turn * beside2), eye), none = 1e-5;'#10 +
    '    if (max(abs(d1), abs(d2)) < none || min(d1 * sign(d2), d2 * sign(d1)) > none) {'#10 +
    '      if (beside1.w == 0.0) return;'#10 +
    '      wide = 1.0;'#10 +
    '    } else if (behind > 0.0 && view.w < 0.5) {'#10 +
    '      a = matrix * vec4(sa * (1.0 + behind), 1.0);'#10 +
    '      b = matrix * vec4(sb * (1.0 + behind), 1.0);'#10 +
    '    }'#10 +
    '  }'#10 +
    '  if (close.z > 1.0) {'#10 +
    '    float far = (dot(sa + sb, view.xyz) * 0.5 - close.x) * close.y;'#10 +
    '    if (far < 0.5)'#10 +
    '      wide = max(wide, floor(2.0 + close.z * 1.75 * (0.5 - max(far, 0.0))));'#10 +
    '  }'#10 +
    '  for (int i = 0; i < 4; i++) {'#10 +
    '    float ca = dot(cut[i], vec4(sa, 1.0));'#10 +
    '    float cb = dot(cut[i], vec4(sb, 1.0));'#10 +
    '    if (ca < 0.0 && cb < 0.0) return;'#10 +
    '    if (ca < 0.0) {'#10 +
    '      a = mix(a, b, ca / (ca - cb));'#10 +
    '      sa = mix(sa, sb, ca / (ca - cb));'#10 +
    '      if (starts > 0.5) da = a.z + a.w;'#10 +
    '    } else if (cb < 0.0) {'#10 +
    '      b = mix(b, a, cb / (cb - ca));'#10 +
    '      sb = mix(sb, sa, cb / (cb - ca));'#10 +
    '      if (starts > 0.5) db = b.z + b.w;'#10 +
    '    }'#10 +
    '  }'#10 +
    '  if (da <= 0.0 && db <= 0.0) return;'#10 +
    '  if (da < 0.0) {'#10 +
    '    a = mix(a, b, da / (da - db));'#10 +
    '    sa = mix(sa, sb, da / (da - db));'#10 +
    '  } else if (db < 0.0) {'#10 +
    '    b = mix(b, a, db / (db - da));'#10 +
    '    sb = mix(sb, sa, db / (db - da));'#10 +
    '  }'#10 +
    '  a.w = max(a.w, 1e-6);'#10 +
    '  b.w = max(b.w, 1e-6);'#10 +
    '  vec2 pa = a.xy / a.w * size * 0.5, pb = b.xy / b.w * size * 0.5;'#10 +
    '  vec2 way = pb - pa;'#10 +
    '  float len = length(way);'#10 +
    '  way = len > 1e-6 ? way / len : vec2(1.0, 0.0);'#10 +
    '  if (ends.y > 0.0) {'#10 +
    '    float part = min(ends.y * scale / max(len, 1e-6), 1.0 / 3.0);'#10 +
    '    vec3 na = a.xyz / a.w, nb = b.xyz / b.w;'#10 +
    '    if (ends.w < 0.5) b = vec4(mix(na, nb, part), 1.0);'#10 +
    '    else a = vec4(mix(nb, na, part), 1.0);'#10 +
    '  }'#10 +
    '  vec4 p = shape.x < 0.5 ? a : b;'#10 +
    '  seen = shape.x < 0.5 ? sa : sb;'#10 +
    '  vec2 move = vec2(-way.y, way.x) * shape.y * (wide + ends.z) * scale * 0.5;'#10 +
    '  if (ends.y <= 0.0 || (shape.x < 0.5) == (ends.w < 0.5))'#10 +
    '  {'#10 +
    '    float go = min(tips.x * scale, len);'#10 +
    '    if (stroke.x > 0.0 && pattern < 0.5) {'#10 +
    '      float all = len / scale;'#10 +
    '      vec2 part = vec2(0.0, 1.0);'#10 +
    '      int number = gl_VertexID / 6;'#10 +
    '      if (run.y > run.x) {'#10 +
    '        part = run.xy;'#10 +
    '        number = int(run.w);'#10 +
    '        float grow = length(place * (second - first)) / max(length(second - first), 1e-9);'#10 +
    '        vec4 m = matrix * vec4(place * middle.xyz + offset, 1.0);'#10 +
    '        all = middle.w * grow * length(vec3(matrix[0][1], matrix[1][1], matrix[2][1])) *'#10 +
    '          size.y * 0.5 / max(m.w, 1e-6) / scale;'#10 +
    '      }'#10 +
    '      vec2 more = run.z > 0.5 ? vec2(0.0) : vec2(min(tips.x, all * 0.5), tips.x);'#10 +
    '      float at = shape.x < 0.5 ? part.x : part.y;'#10 +
    '      float where = more.x + at * all;'#10 +
    '      go = 0.0;'#10 +
    '      if (shape.x < 0.5 && at <= 0.0) go = more.x;'#10 +
    '      if (shape.x > 0.5 && at >= 1.0) go = more.y;'#10 +
    '      where += shape.x < 0.5 ? -go : go;'#10 +
    '      go *= scale;'#10 +
    '      all += more.x + more.y;'#10 +
    '      int row = 0;'#10 +
    '      while (row < int(stroke.z) - 1 && all > lengths[row] * 0.75) row++;'#10 +
    '      cell.x = lengths[row];'#10 +
    '      cell.y = float(row * int(stroke.y) + number % int(stroke.y));'#10 +
    '      float whole = length(size) / scale;'#10 +
    '      cell.z = light.x <= 0.0 ? 1.0 : clamp((all / whole - light.x) /'#10 +
    '        max(light.y - light.x, 1e-9), 0.0, 1.0);'#10 +
    '      spot = vec2(where / max(all, 1e-6), shape.y * 0.5 + 0.5);'#10 +
    '      move *= stroke.x;'#10 +
    '    }'#10 +
    '    float slope = (b.z / b.w - a.z / a.w) / max(len, 1e-6);'#10 +
    '    if (shape.x < 0.5) go = -go;'#10 +
    '    move += way * go;'#10 +
    '    p.z = max(p.z / p.w + slope * go, -1.0) * p.w;'#10 +
    '  }'#10 +
    '  p.xy += move / (size * 0.5) * p.w;'#10 +
    '  along = shape.x * len / scale;'#10 +
    '  gl_Position = p;'#10 +
    '}';
  { After the shapes of the patterns; see LinePatterns. }
  LineFragment =
    'in vec4 tint;'#10 +
    'in vec3 seen;'#10 +
    'noperspective in float along;'#10 +
    'noperspective in vec2 spot;'#10 +
    'flat in vec4 cell;'#10 +
    'uniform vec4 stroke;'#10 +
    'uniform sampler2D image;'#10 +
    'flat in float pattern;'#10 +
    'uniform vec2 fade;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  float cover = tint.a;'#10 +
    { Dashes have soft ends, or they would dance along a slanted line. Inside is how far the
      nearest end of a dash is, and negative in the gaps. }
    '  if (pattern > 0.5) {'#10 +
    '    float inside;'#10 +
    '    if (pattern < 1.5) inside = 1.0 - abs(mod(along + 1.5, 4.0) - 2.0);'#10 +
    '    else {'#10 +
    '      vec4 kind = kinds[int(pattern + 0.5)];'#10 +
    '      float gap = kind.z, first = kind.x > 0.0 ? kind.x + gap : 0.0;'#10 +
    '      float dots = mod(kind.w, 8.0), dashes = floor(kind.w / 8.0) * (kind.y + gap);'#10 +
    '      float at = mod(along + gap * 0.5, first + dashes + dots * (1.0 + gap));'#10 +
    '      float dash = 1.0;'#10 +
    '      if (at < first) dash = kind.x;'#10 +
    '      else if (at < first + dashes) {'#10 +
    '        dash = kind.y;'#10 +
    '        at = mod(at - first, dash + gap);'#10 +
    '      } else at = mod(at - first - dashes, 1.0 + gap);'#10 +
    '      inside = dash * 0.5 - abs(at - (dash + gap) * 0.5);'#10 +
    '    }'#10 +
    '    float step = max(length(vec2(dFdx(along), dFdy(along))), 1e-6);'#10 +
    '    cover *= clamp(inside / step + 0.5, 0.0, 1.0);'#10 +
    '    if (cover < 0.01) discard;'#10 +
    '  }'#10 +
    '  if (cell.x > 0.0) {'#10 +
    '    vec2 all = vec2(textureSize(image, 0));'#10 +
    '    float high = stroke.w;'#10 +
    '    vec2 at = vec2(clamp(spot.x * cell.x, 0.5, cell.x - 0.5),'#10 +
    '      cell.y * high + clamp(spot.y * high, 0.5, high - 0.5));'#10 +
    '    cover *= texture(image, at / all).r * cell.z;'#10 +
    '    if (cover < 0.01) discard;'#10 +
    '  }'#10 +
    '  color = vec4(mix(mix(tint.rgb, vec3(1.0), fade.x), mistColor, fogAt(seen)), cover);'#10 +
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

  { The sheet has how much of each pixel is covered. }
  TextVertex =
    '#version 150'#10 +
    'uniform mat4 matrix;'#10 +
    'uniform vec3 offset;'#10 +
    'uniform sampler2D sheet;'#10 +
    'in vec3 position;'#10 +
    'in vec2 place;'#10 +
    'in vec4 paint;'#10 +
    'out vec2 spot;'#10 +
    'out vec4 tint;'#10 +
    'void main() {'#10 +
    '  spot = place / vec2(textureSize(sheet, 0));'#10 +
    '  tint = paint;'#10 +
    '  gl_Position = matrix * vec4(position + offset, 1.0);'#10 +
    '}';
  TextFragment =
    '#version 150'#10 +
    'uniform sampler2D sheet;'#10 +
    'in vec2 spot;'#10 +
    'in vec4 tint;'#10 +
    'out vec4 color;'#10 +
    'void main() {'#10 +
    '  color = vec4(tint.rgb, tint.a * texture(sheet, spot).r);'#10 +
    '}';

const
  { The sheet of letters. A letter is LetterSize high, with some room above and below. }
  SheetWidth = 2048;
  LetterSize = 64;
  { Between the letters, so that they do not touch in the smaller copies of the sheet }
  LetterGap = 8;
  { For what leans out of its place at the sides }
  LetterSide = 6;
  LetterRow = 96;
  LetterBase = 68;

procedure LoadLibraryOnce;
var
  Handle: TLibHandle;
{$ifdef WINDOWS}
  FindInDriver: function(Name: PAnsiChar): Pointer; stdcall;
{$endif}

  procedure Get(var Method; const Name: string);
  var
    Address: Pointer;
  begin
    if Assigned(SceneFunctionFinder) then
      Address := SceneFunctionFinder(PAnsiChar(AnsiString(Name)))
    else
    begin
      Address := nil;
{$ifdef WINDOWS}
      { The library itself has only what OpenGL 1.1 had. Some drivers answer with a small
        number instead of nil. }
      Address := FindInDriver(PAnsiChar(AnsiString(Name)));
      if (PtrUInt(Address) <= 3) or (PtrUInt(Address) = High(PtrUInt)) then
        Address := nil;
{$endif}
      if Address = nil then
        Address := GetProcedureAddress(Handle, Name);
    end;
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
{$ifdef WINDOWS}
    @FindInDriver := GetProcedureAddress(Handle, 'wglGetProcAddress');
{$endif}
  end;
  Get(glEnable, 'glEnable');
  Get(glDisable, 'glDisable');
  Get(glDepthFunc, 'glDepthFunc');
  Get(glCullFace, 'glCullFace');
  Get(glDepthMask, 'glDepthMask');
  Get(glClear, 'glClear');
  Get(glClearColor, 'glClearColor');
  Get(glViewport, 'glViewport');
  Get(glBlendFuncSeparate, 'glBlendFuncSeparate');
  Get(glPolygonOffset, 'glPolygonOffset');
  Get(glPixelStorei, 'glPixelStorei');
  Get(glReadPixels, 'glReadPixels');
  Get(glDrawArrays, 'glDrawArrays');
  Get(glMultiDrawArrays, 'glMultiDrawArrays');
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
  Get(glTexImage3D, 'glTexImage3D');
  Get(glGetIntegerv, 'glGetIntegerv');
  Get(glDrawBuffer, 'glDrawBuffer');
  Get(glReadBuffer, 'glReadBuffer');
  Get(glGenFramebuffers, 'glGenFramebuffers');
  Get(glDeleteFramebuffers, 'glDeleteFramebuffers');
  Get(glBindFramebuffer, 'glBindFramebuffer');
  Get(glFramebufferTexture2D, 'glFramebufferTexture2D');
  Get(glCheckFramebufferStatus, 'glCheckFramebufferStatus');
  Get(glGenRenderbuffers, 'glGenRenderbuffers');
  Get(glDeleteRenderbuffers, 'glDeleteRenderbuffers');
  Get(glBindRenderbuffer, 'glBindRenderbuffer');
  Get(glRenderbufferStorageMultisample, 'glRenderbufferStorageMultisample');
  Get(glFramebufferRenderbuffer, 'glFramebufferRenderbuffer');
  Get(glBlitFramebuffer, 'glBlitFramebuffer');
  Get(glGetStringi, 'glGetStringi');
  Get(glUniform1i, 'glUniform1i');
  Get(glUniform1f, 'glUniform1f');
  Get(glUniform2f, 'glUniform2f');
  Get(glUniform3f, 'glUniform3f');
  Get(glUniform4f, 'glUniform4f');
  Get(glUniformMatrix3fv, 'glUniformMatrix3fv');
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
    if Inputs[I] <> '' then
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
  glVertexAttribPointer(3, 3, GL_FLOAT, 0, SizeOf(TSceneVertex), Pointer(28));
  glEnableVertexAttribArray(0);
  glEnableVertexAttribArray(1);
  glEnableVertexAttribArray(2);
  glEnableVertexAttribArray(3);
end;

procedure TSceneMesh.Clear;
begin
  inherited Clear;
  FPieces := nil;
  FNumPieced := 0;
end;

function TSceneMesh.Pieces: TMeshPieces;
var
  Normal, Way: TVector3;
  Height: Double;
  I, N: Integer;

  function At(Index: Integer): TVector3;
  begin
    Result := Vector3(FVertices[Index].X, FVertices[Index].Y, FVertices[Index].Z);
  end;

  procedure EndPiece;
  var
    Corners: TCorners;
    J: Integer;
  begin
    if N < 0 then Exit;
    FPieces[N].Count := I - FPieces[N].First;
    Corners := nil;
    SetLength(Corners, FPieces[N].Count);
    for J := 0 to High(Corners) do
      Corners[J] := At(FPieces[N].First + J);
    FPieces[N].Outline := OuterCorners(Corners, Normal);
  end;

begin
  if FNumPieced = FCount then Exit(FPieces);
  FNumPieced := FCount;
  FPieces := nil;
  N := -1;
  Normal := Vector3(0, 0, 0);
  Height := 0;
  I := 0;
  while I < FCount do
  begin
    Way := Normalize3(Cross3(Sub3(At(I + 1), At(I)), Sub3(At(I + 2), At(I))));
    if (N < 0) or (Dot3(Way, Normal) < 0.99999) or
      (Abs(Dot3(At(I), Normal) - Height) > 1e-4 * Max(1, Abs(Height))) then
    begin
      EndPiece;
      Inc(N);
      if N >= Length(FPieces) then SetLength(FPieces, N * 2 + 16);
      FPieces[N].First := I;
      Normal := Way;
      Height := Dot3(At(I), Normal);
    end;
    Inc(I, 3);
  end;
  EndPiece;
  SetLength(FPieces, N + 1);
  Result := FPieces;
end;

procedure TSceneMesh.AddCorner(const P, Normal, Spot: TVector3; Color: TColor; Alpha: Byte);
begin
  if FCount >= Length(FVertices) then
    SetLength(FVertices, Max(48, FCount * 2));
  Color := ColorToRGB(Color);
  with FVertices[FCount] do
  begin
    X := P.X - FOrigin.X;
    Y := P.Y - FOrigin.Y;
    Z := P.Z - FOrigin.Z;
    NormalX := Normal.X;
    NormalY := Normal.Y;
    NormalZ := Normal.Z;
    Across := Spot.X;
    Up := Spot.Y;
    Depth := Spot.Z;
  end;
  FVertices[FCount].Color[0] := Color and $FF;
  FVertices[FCount].Color[1] := Color shr 8 and $FF;
  FVertices[FCount].Color[2] := Color shr 16 and $FF;
  FVertices[FCount].Color[3] := Alpha;
  Inc(FCount);
  FSent := False;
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
  Vertex.Across := 0;
  Vertex.Up := 0;
  Vertex.Depth := 1;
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

procedure DescribeLine(Size: Integer);
begin
  glVertexAttribPointer(0, 3, GL_FLOAT, 0, Size, nil);
  glVertexAttribPointer(1, 3, GL_FLOAT, 0, Size, Pointer(12));
  glVertexAttribPointer(2, 4, GL_FLOAT, 0, Size, Pointer(24));
  glVertexAttribPointer(3, 4, GL_UNSIGNED_BYTE, 1, Size, Pointer(40));
  glEnableVertexAttribArray(0);
  glEnableVertexAttribArray(1);
  glEnableVertexAttribArray(2);
  glEnableVertexAttribArray(3);
end;

procedure TSceneLines.DescribeVertex;
begin
  DescribeLine(SizeOf(TSceneLineVertex));
end;

const
  { Along the line and to its side, for two triangles }
  StripCorners: array[0..5, 0..1] of Single =
    ((0, -1), (1, -1), (1, 1), (0, -1), (1, 1), (0, 1));

{ What all corners of the strip have in common }
function LineBetween(const A, B: TVector3; Color: TColor; Width: Single;
  Pattern: TLinePattern): TSceneLineVertex;
begin
  Result.X1 := A.X;
  Result.Y1 := A.Y;
  Result.Z1 := A.Z;
  Result.X2 := B.X;
  Result.Y2 := B.Y;
  Result.Z2 := B.Z;
  Result.Width := Width;
  Result.Pattern := Ord(Pattern);
  Color := ColorToRGB(Color);
  Result.Color[0] := Color and $FF;
  Result.Color[1] := Color shr 8 and $FF;
  Result.Color[2] := Color shr 16 and $FF;
  Result.Color[3] := 255;
end;

procedure TSceneLines.AddLine(const A, B: TVector3; Color: TColor; Width: Single;
  Pattern: TLinePattern; Curved: Boolean);
var
  Vertex: TSceneLineVertex;
  I: Integer;
begin
  Vertex := LineBetween(Sub3(A, FOrigin), Sub3(B, FOrigin), Color, Width, Pattern);
  if Curved then Vertex.Width := -Width;
  if FCount + 6 > Length(FVertices) then
    SetLength(FVertices, Max(48, FCount * 2));
  for I := 0 to 5 do
  begin
    Vertex.Along := StripCorners[I, 0];
    Vertex.Side := StripCorners[I, 1];
    FVertices[FCount + I] := Vertex;
  end;
  Inc(FCount, 6);
  FSent := False;
end;

{ TSceneProfiles }

function TSceneProfiles.VertexSize: Integer;
begin
  Result := SizeOf(TSceneProfileVertex);
end;

function TSceneProfiles.Data: Pointer;
begin
  Result := @FVertices[0];
end;

procedure DescribeEdge(Size: Integer);
begin
  DescribeLine(Size);
  glVertexAttribPointer(4, 4, GL_SHORT, 1, Size, Pointer(44));
  glVertexAttribPointer(5, 3, GL_SHORT, 1, Size, Pointer(52));
  glEnableVertexAttribArray(4);
  glEnableVertexAttribArray(5);
end;

procedure TSceneProfiles.DescribeVertex;
begin
  DescribeEdge(SizeOf(TSceneProfileVertex));
end;

function EdgeBetween(const A, B, Normal1, Normal2: TVector3; Color: TColor; Width: Single;
  Pattern: TLinePattern; Always: Boolean): TSceneProfileVertex;

  procedure Put(const Normal: TVector3; out Parts: array of SmallInt);
  var
    N: TVector3;
  begin
    N := Scale3(Normalize3(Normal), 32767);
    Parts[0] := Round(N.X);
    Parts[1] := Round(N.Y);
    Parts[2] := Round(N.Z);
    Parts[3] := 0;
  end;

begin
  Result.Line := LineBetween(A, B, Color, Width, Pattern);
  Put(Normal1, Result.Normal1);
  Put(Normal2, Result.Normal2);
  if Always then Result.Normal1[3] := High(SmallInt);
end;

procedure TSceneProfiles.AddLine(const A, B, Normal1, Normal2: TVector3; Color: TColor;
  Width: Single; Pattern: TLinePattern; Always, Curved: Boolean);
var
  Vertex: TSceneProfileVertex;
  I: Integer;
begin
  Vertex := EdgeBetween(Sub3(A, FOrigin), Sub3(B, FOrigin), Normal1, Normal2, Color, Width,
    Pattern, Always);
  if Curved then Vertex.Line.Width := -Width;
  if FCount + 6 > Length(FVertices) then
    SetLength(FVertices, Max(48, FCount * 2));
  for I := 0 to 5 do
  begin
    Vertex.Line.Along := StripCorners[I, 0];
    Vertex.Line.Side := StripCorners[I, 1];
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

{ Copies a bitmap, smaller when a side is longer than MaxPictureSide }
procedure TakePixels(Bitmap: TBitmap; UseAlpha: Boolean; out Pixels: TScenePixels;
  out PixelWidth, PixelHeight: Integer);
var
  Source: TBitmap;
  Row: PLongWord;
  X, Y: Integer;
  Whole: LongWord;

  { Each new pixel is the middle of four. }
  procedure Halve;
  var
    X, Y, Wide, High, X2, Y2, Part: Integer;
    A, B, C, D, Mixed: LongWord;
  begin
    Wide := Max(1, PixelWidth div 2);
    High := Max(1, PixelHeight div 2);
    { The place that is written is never after one that is still to be read. }
    for Y := 0 to High - 1 do
      for X := 0 to Wide - 1 do
      begin
        X2 := Min(X * 2 + 1, PixelWidth - 1);
        Y2 := Min(Y * 2 + 1, PixelHeight - 1);
        A := Pixels[Y * 2 * PixelWidth + X * 2];
        B := Pixels[Y * 2 * PixelWidth + X2];
        C := Pixels[Y2 * PixelWidth + X * 2];
        D := Pixels[Y2 * PixelWidth + X2];
        Mixed := 0;
        for Part := 0 to 3 do
          Mixed := Mixed or ((A shr (Part * 8) and $FF + B shr (Part * 8) and $FF +
            C shr (Part * 8) and $FF + D shr (Part * 8) and $FF + 2) div 4) shl (Part * 8);
        Pixels[Y * Wide + X] := Mixed;
      end;
    PixelWidth := Wide;
    PixelHeight := High;
    SetLength(Pixels, Wide * High);
  end;

begin
  Pixels := nil;
  PixelWidth := 0;
  PixelHeight := 0;
  if (Bitmap = nil) or (Bitmap.Width <= 0) or (Bitmap.Height <= 0) then Exit;
  Whole := $FF000000;
  if UseAlpha and (Bitmap.PixelFormat = pf32bit) then Whole := 0;
  Source := Bitmap;
  try
    if Bitmap.PixelFormat <> pf32bit then
    begin
      Source := TBitmap.Create;
      Source.Assign(Bitmap);
      Source.PixelFormat := pf32bit;
    end;
    SetLength(Pixels, Source.Width * Source.Height);
    PixelWidth := Source.Width;
    PixelHeight := Source.Height;
    for Y := 0 to PixelHeight - 1 do
    begin
      Row := Source.ScanLine[Y];
      for X := 0 to PixelWidth - 1 do
        Pixels[Y * PixelWidth + X] := Row[X] or Whole;
    end;
  finally
    if Source <> Bitmap then Source.Free;
  end;
  while Max(PixelWidth, PixelHeight) > MaxPictureSide do
    Halve;
end;

procedure TScenePicture.SetBitmap(Bitmap: TBitmap);
begin
  TakePixels(Bitmap, False, FPixels, FPixelWidth, FPixelHeight);
  FTextureSent := False;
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

{ For the texture that was just sent }
procedure SmoothTexture;
var
  Most: Integer;
begin
  glGenerateMipmap(GL_TEXTURE_2D);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  if not HasAnisotropy then Exit;
  Most := 1;
  glGetIntegerv(GL_MAX_TEXTURE_MAX_ANISOTROPY, @Most);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_ANISOTROPY, Min(Most, 8));
end;

procedure TScenePicture.SendTexture;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D, FTexture);
  if FTextureSent then Exit;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, FPixelWidth, FPixelHeight, 0, GL_BGRA,
    GL_UNSIGNED_BYTE, @FPixels[0]);
  SmoothTexture;
  FTextureSent := True;
end;

{ TSceneTexture }

function TSceneTexture.VertexSize: Integer;
begin
  Result := 0;
end;

function TSceneTexture.Data: Pointer;
begin
  Result := nil;
end;

procedure TSceneTexture.DescribeVertex;
begin
end;

procedure TSceneTexture.SetBitmap(Bitmap: TBitmap; UseAlpha: Boolean);
var
  I: Integer;
begin
  TakePixels(Bitmap, UseAlpha, FPixels, FPixelWidth, FPixelHeight);
  FTextureSent := False;
  FHasHoles := False;
  for I := 0 to High(FPixels) do
    if FPixels[I] shr 24 < 128 then
    begin
      FHasHoles := True;
      Break;
    end;
end;

procedure TSceneTexture.SendTexture;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D, FTexture);
  if FTextureSent then Exit;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, FPixelWidth, FPixelHeight, 0, GL_BGRA,
    GL_UNSIGNED_BYTE, @FPixels[0]);
  SmoothTexture;
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
  FTextureSent := True;
end;

{ TSceneLight }

destructor TSceneLight.Destroy;
begin
  FLayers.Free;
  inherited Destroy;
end;

function TSceneLight.VertexSize: Integer;
begin
  Result := 0;
end;

function TSceneLight.Data: Pointer;
begin
  Result := nil;
end;

procedure TSceneLight.DescribeVertex;
begin
end;

procedure TSceneLight.Clear;
begin
  inherited Clear;
  SetPicture(nil);
end;

procedure TSceneLight.SetPicture(const Picture: ILightPicture);
begin
  if Picture = FPicture then Exit;
  FPicture := Picture;
  FTextureSent := False;
  FreeAndNil(FLayers);
end;

procedure TSceneLight.SendTexture;
var
  First, I, Width, Height: Integer;
  Pixels: TArray<LongWord>;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D, FTexture);
  if FTextureSent then Exit;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  First := 0;
  while FPicture.Width shr First > MaxPictureSide do Inc(First);
  for I := First to FPicture.NumLevels - 1 do
  begin
    FPicture.Pack(I, Width, Height, Pixels);
    glTexImage2D(GL_TEXTURE_2D, I - First, GL_RGB9_E5, Width, Height, 0, GL_RGB,
      GL_UNSIGNED_INT_5_9_9_9_REV, @Pixels[0]);
  end;
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, FPicture.NumLevels - 1 - First);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  FTextureSent := True;
end;

{ TSceneLightLayers }

function TSceneLightLayers.VertexSize: Integer;
begin
  Result := 0;
end;

function TSceneLightLayers.Data: Pointer;
begin
  Result := nil;
end;

procedure TSceneLightLayers.DescribeVertex;
begin
end;

procedure TSceneLightLayers.SendTexture;
var
  Light: TLightColors;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D_ARRAY, FTexture);
  if FTextureSent then Exit;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
  Light := FPicture.Layers;
  glTexImage3D(GL_TEXTURE_2D_ARRAY, 0, GL_RGB16F, LayerWidth, LayerHeight, NumLayers, 0,
    GL_RGB, GL_FLOAT, @Light[0]);
  glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_WRAP_S, GL_REPEAT);
  glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  FTextureSent := True;
end;

{ TSceneCurves }

function TSceneCurves.VertexSize: Integer;
begin
  Result := SizeOf(TSceneCurveVertex);
end;

function TSceneCurves.Data: Pointer;
begin
  Result := FVertices;
end;

procedure TSceneCurves.DescribeVertex;
const
  Size = SizeOf(TSceneCurveVertex);
begin
  DescribeEdge(Size);
  glVertexAttribPointer(6, 4, GL_FLOAT, 0, Size, Pointer(SizeOf(TSceneProfileVertex)));
  glVertexAttribPointer(7, 4, GL_FLOAT, 0, Size, Pointer(SizeOf(TSceneProfileVertex) + 16));
  glEnableVertexAttribArray(6);
  glEnableVertexAttribArray(7);
end;

procedure TSceneCurves.Clear;
begin
  inherited Clear;
  FVertices := nil;
  FNumber := 0;
end;

procedure TSceneCurves.BeginCurve(const Middle: TVector3; Total: Double; Closed: Boolean);
begin
  FMiddle := Sub3(Middle, FOrigin);
  FTotal := Total;
  FDone := 0;
  FClosed := Closed;
  { Large numbers are not exact in the shader. }
  FNumber := (FNumber + 1) mod 65536;
end;

procedure TSceneCurves.AddLine(const A, B, Normal1, Normal2: TVector3; Color: TColor;
  Width: Single; Always: Boolean);
const
  { What is left at the end comes from rounding. }
  Rest = 1e-6;
var
  Vertex: TSceneCurveVertex;
  I: Integer;
begin
  if FTotal <= 0 then Exit;
  Vertex.Edge := EdgeBetween(Sub3(A, FOrigin), Sub3(B, FOrigin), Normal1, Normal2, Color,
    Width, lpSolid, Always);
  Vertex.Middle[0] := FMiddle.X;
  Vertex.Middle[1] := FMiddle.Y;
  Vertex.Middle[2] := FMiddle.Z;
  Vertex.Total := FTotal;
  Vertex.From := FDone / FTotal;
  FDone := FDone + Length3(Sub3(B, A));
  Vertex.To_ := FDone / FTotal;
  if Vertex.To_ > 1 - Rest then Vertex.To_ := 1;
  Vertex.Closed := Ord(FClosed);
  Vertex.Number := FNumber;
  if FCount + 6 > Length(FVertices) then
    SetLength(FVertices, Max(48, FCount * 2));
  for I := 0 to 5 do
  begin
    Vertex.Edge.Line.Along := StripCorners[I, 0];
    Vertex.Edge.Line.Side := StripCorners[I, 1];
    FVertices[FCount + I] := Vertex;
  end;
  Inc(FCount, 6);
  FSent := False;
end;

{ TSceneStrokes }

function TSceneStrokes.VertexSize: Integer;
begin
  Result := 0;
end;

function TSceneStrokes.Data: Pointer;
begin
  Result := nil;
end;

procedure TSceneStrokes.DescribeVertex;
begin
end;

procedure TSceneStrokes.Clear;
begin
  inherited Clear;
  FLengths := nil;
  FCover := nil;
  FTextureSent := False;
end;

function TSceneStrokes.IsEmpty: Boolean;
begin
  Result := FLengths = nil;
end;

procedure TSceneStrokes.SetSize(const Lengths: array of Integer; Variants, Thick,
  High: Integer;
  Least, Full: Double);
var
  I: Integer;
begin
  Clear;
  if (Length(Lengths) = 0) or (Variants < 1) or (Thick < 1) then Exit;
  SetLength(FLengths, Min(Length(Lengths), MostLengths));
  FWidth := 1;
  for I := 0 to System.High(FLengths) do
  begin
    FLengths[I] := EnsureRange(Lengths[I], 1, 1024);
    FWidth := Max(FWidth, FLengths[I]);
  end;
  FVariants := Variants;
  FThick := Thick;
  FHigh := EnsureRange(High, 1, 64);
  FLeast := Least;
  FFull := Full;
  SetLength(FCover, FWidth * FHigh * FVariants * Length(FLengths));
end;

procedure TSceneStrokes.SetStroke(Row, Variant: Integer; Bitmap: TBitmap);
var
  X, Y, From, To_, I, Sum: Integer;
  Line: PByte;
  Long, Step: Integer;
  At, Part, Value, Below: Double;

  { How dark the picture is there, from 0 to 1 }
  function DarkAt(AX, AY: Integer): Double;
  begin
    AX := EnsureRange(AX, 0, Bitmap.Width - 1);
    AY := EnsureRange(AY, 0, Bitmap.Height - 1);
    Line := Bitmap.ScanLine[AY];
    Result := 1 - Line[AX * 4 + 1] / 255;
  end;

begin
  if (Row < 0) or (Row > High(FLengths)) or (Variant < 0) or (Variant >= FVariants) or
    (Bitmap.Width = 0) or (Bitmap.Height = 0) then Exit;
  Bitmap.PixelFormat := pf32bit;
  Long := FLengths[Row];
  for Y := 0 to FHigh - 1 do
  begin
    At := (Y + 0.5) * Bitmap.Height / FHigh - 0.5;
    Step := Floor(At);
    Part := At - Step;
    for X := 0 to Long - 1 do
    begin
      { What several pixels had becomes one. }
      From := X * Bitmap.Width div Long;
      To_ := Max(From, (X + 1) * Bitmap.Width div Long - 1);
      Value := 0;
      Below := 0;
      for I := From to To_ do
      begin
        Value := Value + DarkAt(I, Step);
        Below := Below + DarkAt(I, Step + 1);
      end;
      Sum := Round((Value * (1 - Part) + Below * Part) / (To_ - From + 1) * 255);
      FCover[((Row * FVariants + Variant) * FHigh + Y) * FWidth + X] :=
        EnsureRange(Sum, 0, 255);
    end;
  end;
  FTextureSent := False;
end;

procedure TSceneStrokes.SendTexture;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D, FTexture);
  if FTextureSent then Exit;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, FWidth, FHigh * FVariants * Length(FLengths), 0,
    GL_RED, GL_UNSIGNED_BYTE, @FCover[0]);
  { Smaller copies would mix the rows. }
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  FTextureSent := True;
end;

{ TSceneText }

{ The next letter of a text in UTF-16, or 0 at its end }
function NextCode(const Text: UnicodeString; var Index: Integer): LongWord;
begin
  if Index > Length(Text) then Exit(0);
  Result := Ord(Text[Index]);
  Inc(Index);
  if (Result >= $D800) and (Result < $DC00) and (Index <= Length(Text)) and
    (Ord(Text[Index]) and $FC00 = $DC00) then
  begin
    Result := $10000 + (Result and $3FF) shl 10 + Ord(Text[Index]) and $3FF;
    Inc(Index);
  end;
end;

function LetterText(Code: LongWord): string;
var
  Wide: UnicodeString;
begin
  if Code < $10000 then
    Wide := WideChar(Code)
  else
    Wide := UnicodeString(WideChar($D800 + (Code - $10000) shr 10)) +
      WideChar($DC00 + Code and $3FF);
  Result := UTF8Encode(Wide);
end;

{ White, with room for what the caller draws on it }
function NewSheet(Width, Height: Integer): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(Width, Height);
  Result.Canvas.Brush.Color := clWhite;
  Result.Canvas.FillRect(Rect(0, 0, Width, Height));
end;

procedure DrawLetter(Bitmap: TBitmap; X, Baseline: Double; Code: LongWord;
  const Font: TFontSpec);
begin
  if Assigned(SceneLetterDrawer) then
    SceneLetterDrawer(Bitmap, X, Baseline, LetterSize, LetterText(Code))
  else if Bitmap.Canvas.Context <> nil then
    Bitmap.Canvas.Context.DrawTextAt(X, Baseline, LetterText(Code), Font, LetterSize);
end;

function TSceneText.VertexSize: Integer;
begin
  Result := SizeOf(TSceneTextVertex);
end;

function TSceneText.Data: Pointer;
begin
  Result := @FVertices[0];
end;

procedure TSceneText.DescribeVertex;
begin
  glVertexAttribPointer(0, 3, GL_FLOAT, 0, SizeOf(TSceneTextVertex), nil);
  glVertexAttribPointer(1, 2, GL_FLOAT, 0, SizeOf(TSceneTextVertex), Pointer(12));
  glVertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, 1, SizeOf(TSceneTextVertex), Pointer(20));
  glEnableVertexAttribArray(0);
  glEnableVertexAttribArray(1);
  glEnableVertexAttribArray(2);
end;

function TSceneText.Font: TFontSpec;
begin
  Result.Name := FFontName;
  Result.Height := -LetterSize;
  Result.Color := clBlack;
  Result.Style := FFontStyle;
end;

procedure TSceneText.SetFontName(const Value: string);
begin
  if Value = FFontName then Exit;
  ForgetLetters;
  FFontName := Value;
end;

procedure TSceneText.SetFontStyle(Value: TFontStyles);
begin
  if Value = FFontStyle then Exit;
  ForgetLetters;
  FFontStyle := Value;
end;

procedure TSceneText.ForgetLetters;
begin
  if FCount > 0 then
    raise ESceneError.Create('The font can only change while there is no text.');
  FLetters := nil;
  FNextLeft := 0;
  FNextTop := 0;
  FCapHeight := 0;
  FTextureSent := False;
end;

{ No backend tells the height of a capital letter, so this looks at one. }
procedure TSceneText.MeasureCapital;
var
  Sheet: TBitmap;
  Row: PLongWord;
  X, Y, First: Integer;
begin
  Sheet := NewSheet(LetterSize * 2, LetterRow);
  try
    DrawLetter(Sheet, LetterSide, LetterBase, Ord('H'), Font);
    First := -1;
    for Y := 0 to LetterBase - 1 do
    begin
      Row := Sheet.ScanLine[Y];
      for X := 0 to Sheet.Width - 1 do
        if (First < 0) and (Row[X] shr 8 and $FF < 128) then
          First := Y;
    end;
  finally
    Sheet.Free;
  end;
  { Without fonts, as most of them are }
  if First < 0 then
    FCapHeight := LetterSize * 0.72
  else
    FCapHeight := LetterBase - First;
end;

{ Gives a new letter its place in the sheet. }
function TSceneText.FindLetter(Code: LongWord): Integer;
var
  Low, High, I: Integer;
  Letter: TSceneLetter;
begin
  Low := 0;
  High := Length(FLetters) - 1;
  while Low <= High do
  begin
    Result := (Low + High) div 2;
    if FLetters[Result].Code = Code then Exit;
    if FLetters[Result].Code < Code then
      Low := Result + 1
    else
      High := Result - 1;
  end;
  Letter.Code := Code;
  Letter.Step := Backend.MeasureTextAt(LetterText(Code), Font, LetterSize);
  Letter.Width := 0;
  Letter.Left := 0;
  Letter.Top := 0;
  if (Code > 32) and (Code <> $A0) and (Code <> $3000) then
  begin
    Letter.Width := Min(Ceil(Letter.Step) + 2 * LetterSide, SheetWidth);
    if FNextLeft + Letter.Width > SheetWidth then
    begin
      FNextLeft := 0;
      Inc(FNextTop, LetterRow + LetterGap);
    end;
    { That is after about 2500 different ones. }
    if FNextTop + LetterRow > MaxPictureSide then
      Letter.Width := 0
    else
    begin
      Letter.Left := FNextLeft;
      Letter.Top := FNextTop;
      Inc(FNextLeft, Letter.Width + LetterGap);
      FTextureSent := False;
    end;
  end;
  SetLength(FLetters, Length(FLetters) + 1);
  for I := Length(FLetters) - 1 downto Low + 1 do
    FLetters[I] := FLetters[I - 1];
  FLetters[Low] := Letter;
  Result := Low;
end;

function TSceneText.TextWidth(const Text: string): Double;
var
  Wide: UnicodeString;
  Index, Found: Integer;
  Code: LongWord;
begin
  if FCapHeight = 0 then MeasureCapital;
  Wide := UTF8Decode(Text);
  Index := 1;
  Result := 0;
  repeat
    Code := NextCode(Wide, Index);
    if Code <> 0 then
    begin
      { The search can move the list. }
      Found := FindLetter(Code);
      Result := Result + FLetters[Found].Step / FCapHeight;
    end;
  until Code = 0;
end;

procedure TSceneText.AddText(const Place, Across, Up: TVector3; const Text: string;
  Color: TColor);
const
  Corners: array[0..5, 0..1] of Integer = ((0, 0), (1, 0), (1, 1), (0, 0), (1, 1), (0, 1));
var
  Wide: UnicodeString;
  Index, Found, I: Integer;
  Code: LongWord;
  Letter: TSceneLetter;
  At, X, Y: Double;
  P: TVector3;
  Vertex: TSceneTextVertex;
begin
  if FCapHeight = 0 then MeasureCapital;
  Color := ColorToRGB(Color);
  Vertex.Color[0] := Color and $FF;
  Vertex.Color[1] := Color shr 8 and $FF;
  Vertex.Color[2] := Color shr 16 and $FF;
  Vertex.Color[3] := 255;
  Wide := UTF8Decode(Text);
  Index := 1;
  At := 0;
  repeat
    Code := NextCode(Wide, Index);
    if Code = 0 then Break;
    Found := FindLetter(Code);
    Letter := FLetters[Found];
    if Letter.Width > 0 then
    begin
      if FCount + 6 > Length(FVertices) then
        SetLength(FVertices, Max(96, FCount * 2));
      for I := 0 to 5 do
      begin
        X := At - LetterSide + Corners[I, 0] * Letter.Width;
        Y := LetterBase - LetterRow + Corners[I, 1] * LetterRow;
        P := Add3(Sub3(Place, FOrigin), Add3(Scale3(Across, X / FCapHeight),
          Scale3(Up, Y / FCapHeight)));
        Vertex.X := P.X;
        Vertex.Y := P.Y;
        Vertex.Z := P.Z;
        Vertex.Across := Letter.Left + Corners[I, 0] * Letter.Width;
        Vertex.Down := Letter.Top + LetterRow - Corners[I, 1] * LetterRow;
        FVertices[FCount] := Vertex;
        Inc(FCount);
      end;
    end;
    At := At + Letter.Step;
  until False;
  FSent := False;
end;

procedure TSceneText.SendTexture;
var
  Sheet: TBitmap;
  Cover: array of Byte;
  Row: PLongWord;
  X, Y, I, High: Integer;
begin
  if FTexture = 0 then
    glGenTextures(1, @FTexture);
  glBindTexture(GL_TEXTURE_2D, FTexture);
  if FTextureSent then Exit;
  High := FNextTop + LetterRow;
  Cover := nil;
  SetLength(Cover, SheetWidth * High);
  Sheet := NewSheet(SheetWidth, High);
  try
    for I := 0 to Length(FLetters) - 1 do
      if FLetters[I].Width > 0 then
        DrawLetter(Sheet, FLetters[I].Left + LetterSide, FLetters[I].Top + LetterBase,
          FLetters[I].Code, Font);
    for Y := 0 to High - 1 do
    begin
      Row := Sheet.ScanLine[Y];
      for X := 0 to SheetWidth - 1 do
        Cover[Y * SheetWidth + X] := 255 - Row[X] shr 8 and $FF;
    end;
  finally
    Sheet.Free;
  end;
  glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, SheetWidth, High, 0, GL_RED, GL_UNSIGNED_BYTE,
    @Cover[0]);
  SmoothTexture;
  FTextureSent := True;
end;

{ TScenePainter }

function FindSpots(AProgram: Cardinal): TSceneSpots;
var
  I: Integer;

  function Find(const Name: AnsiString): Integer;
  begin
    Result := glGetUniformLocation(AProgram, PAnsiChar(Name));
  end;

begin
  Result.Matrix := Find('matrix');
  Result.Place := Find('place');
  Result.Turn := Find('turn');
  Result.Offset := Find('offset');
  Result.Light := Find('light');
  Result.Back := Find('back');
  Result.Paint := Find('paint');
  Result.Flip := Find('flip');
  Result.Image := Find('image');
  Result.UsesImage := Find('usesImage');
  Result.Fade := Find('fade');
  Result.Size := Find('size');
  Result.Scale := Find('scale');
  Result.Ends := Find('ends');
  Result.View := Find('view');
  Result.Shaded := Find('shaded');
  Result.InSun := Find('inSun');
  for I := 0 to High(Result.Cuts) do
    Result.Cuts[I] := Find(AnsiString('cut[' + IntToStr(I) + ']'));
  Result.Surface := Find('surface');
  Result.Net := Find('net');
  Result.Dotted := Find('dotted');
  Result.Close := Find('close');
  Result.Behind := Find('behind');
  Result.ByAxis := Find('byAxis');
  Result.Axes := Find('axes');
  Result.Starts := Find('starts');
end;

function NewLook: TSceneLook;
begin
  Result.Place := NoPlace3;
  Result.Color := clNone;
  Result.BackColor := clNone;
  Result.HasBack := True;
  Result.Texture := nil;
  Result.Opacity := 1;
  Result.Hides := True;
  Result.Fade := 0;
  Result.Shaded := True;
  Result.Real := False;
  Result.Metal := 0;
  Result.Rough := 0;
  Result.InSun := True;
  Result.Net := False;
  Result.Receives := True;
end;

{ The beginning of LineFragment }
function LinePatterns: string;
var
  Pattern: TLinePattern;
  Shapes: string;
begin
  Shapes := '';
  for Pattern := Low(TLinePattern) to High(TLinePattern) do
    with PatternShapes[Pattern] do
    begin
      if Shapes <> '' then Shapes := Shapes + ', ';
      Shapes := Shapes + Format('vec4(%d.%d, %d.%d, %d.%d, %d.0)', [Trunc(Long),
        Round(Frac(Long) * 10), Trunc(Dash), Round(Frac(Dash) * 10), Trunc(Gap),
        Round(Frac(Gap) * 10), Dashes * 8 + Dots]);
    end;
  Result := Format('#version 150'#10'const vec4 kinds[%d] = vec4[%0:d](%s);'#10,
    [Length(PatternShapes), Shapes]);
end;

constructor TScenePainter.Create;
var
  I: Integer;
begin
  inherited Create;
  FEdgeAxes := NoPlace3;
  FItems := TFPList.Create;
  LoadLibraryOnce;
  glGenVertexArrays(1, @FSkyArray);
  { Some systems want an array for checking a program. }
  glBindVertexArray(FSkyArray);
  FSkyProgram := BuildProgram(SkyVertex, SkyFragment, []);
  FMeshProgram := BuildProgram(MeshVertex, MeshFragment, ['position', 'normal', 'paint', 'spot']);
  FMeshSpots := FindSpots(FMeshProgram);
  FLineProgram := BuildProgram(LineVertex, LinePatterns + FogPart + LineFragment, ['first',
    'second', 'shape', 'paint',
    'beside1', 'beside2', 'middle', 'run']);
  FLineSpots := FindSpots(FLineProgram);
  FStrokeSpot := glGetUniformLocation(FLineProgram, 'stroke');
  FLightSpot := glGetUniformLocation(FLineProgram, 'light');
  for I := 0 to High(FLengthSpots) do
    FLengthSpots[I] := glGetUniformLocation(FLineProgram,
      PAnsiChar(AnsiString(Format('lengths[%d]', [I]))));
  FPictureProgram := BuildProgram(PictureVertex, PictureFragment, ['position', 'place']);
  FTextProgram := BuildProgram(TextVertex, TextFragment, ['position', 'place', 'paint']);
  { A mesh has the place in the texture as its fourth value. }
  FCastProgram := BuildProgram(CastVertex, CastFragment, ['position', '', '', 'spot']);
  FCastSpots := FindSpots(FCastProgram);
  FWalkProgram := BuildProgram(MeshVertex, WalkFragment, ['position', 'normal', '', 'spot']);
  FWalkSpots := FindSpots(FWalkProgram);
  FCornerProgram := BuildProgram(SkyVertex, CornerFragment, []);
  FGroundProgram := BuildProgram(GroundVertex, GroundFragment, []);
  FBackdropProgram := BuildProgram(BackdropVertex, BackdropFragment, []);
  FAroundProgram := BuildProgram(SkyVertex, AroundFragment, []);
end;

destructor TScenePainter.Destroy;
var
  I: Integer;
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
    if FShadowBuffer <> 0 then glDeleteFramebuffers(1, @FShadowBuffer);
    for I := 0 to High(FMaps) do
      if FMaps[I].Texture <> 0 then glDeleteTextures(1, @FMaps[I].Texture);
    PrepareWalk(0, 0);
    if FWalkProgram <> 0 then glDeleteProgram(FWalkProgram);
    if FCornerProgram <> 0 then glDeleteProgram(FCornerProgram);
    if FCastProgram <> 0 then glDeleteProgram(FCastProgram);
    if FGroundProgram <> 0 then glDeleteProgram(FGroundProgram);
    if FBackdropProgram <> 0 then glDeleteProgram(FBackdropProgram);
    if FAroundProgram <> 0 then glDeleteProgram(FAroundProgram);
    if FSkyProgram <> 0 then glDeleteProgram(FSkyProgram);
    if FMeshProgram <> 0 then glDeleteProgram(FMeshProgram);
    if FLineProgram <> 0 then glDeleteProgram(FLineProgram);
    if FPictureProgram <> 0 then glDeleteProgram(FPictureProgram);
    if FTextProgram <> 0 then glDeleteProgram(FTextProgram);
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
  FTextProgram := 0;
  FCastProgram := 0;
  FGroundProgram := 0;
  FBackdropProgram := 0;
  FAroundProgram := 0;
  FShadowBuffer := 0;
  FillChar(FMaps, SizeOf(FMaps), 0);
  FWalkProgram := 0;
  FCornerProgram := 0;
  FillChar(FWalkPictures, SizeOf(FWalkPictures), 0);
  FWalkBuffer := 0;
  FWalkDepth := 0;
  FWalkWidth := 0;
  FWalkHeight := 0;
end;

{ An item can be freed at any time, but the memory of the card only while drawing. }
procedure TScenePainter.Forget(Item: TSceneItem);
begin
  SetLength(FDead, Length(FDead) + 3);
  FDead[High(FDead) - 2] := Item.FArray;
  FDead[High(FDead) - 1] := Item.FBuffer;
  FDead[High(FDead)] := Item.FTexture;
  FItems.Remove(Item);
  Item.FPainter := nil;
  Item.FArray := 0;
  Item.FBuffer := 0;
  Item.FTexture := 0;
  Item.FSent := False;
  Item.FTextureSent := False;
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

{ Without perspective nothing is behind the eye, unless the camera says where it starts. }
function TScenePainter.CutsFront: Boolean;
var
  Front: Double;
begin
  Result := (FCamera.Projection = pkPerspective) or FCamera.GetFront(Front);
end;

{ Without perspective, axes and guides that go on far beyond the depth of the camera are drawn
  as if they were at its end. }
procedure TScenePainter.KeepDepth;
begin
  if CutsFront then
    glDisable(GL_DEPTH_CLAMP)
  else
    glEnable(GL_DEPTH_CLAMP);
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
  FCuts.Count := 0;
  glDepthFunc(GL_LEQUAL);
  KeepDepth;
  glDisable(GL_CULL_FACE);
  glEnable(GL_MULTISAMPLE);
  glEnable(GL_BLEND);
  glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
  FCasting := False;
  FWalking := False;
  SendSun(FMeshProgram, False);
  SendCorners(FMeshProgram, False);
  LightAround(nil, 0, 0);
  EndFog;
end;

procedure TScenePainter.SendFog(AProgram: Cardinal);
begin
  glUseProgram(AProgram);
  glUniform3f(glGetUniformLocation(AProgram, 'mist'), FFog.First,
    1 / Max(FFog.Last - FFog.First, 1e-3), Ord(FFog.Color <> clNone));
  if FFog.Color <> clNone then
    SendColor(AProgram, 'mistColor', FFog.Color);
end;

procedure TScenePainter.BeginFog(const Fog: TSceneFog);
begin
  FFog := Fog;
  SendFog(FMeshProgram);
  SendFog(FLineProgram);
  SendFog(FGroundProgram);
end;

procedure TScenePainter.EndFog;
var
  None: TSceneFog;
begin
  None.Color := clNone;
  None.First := 0;
  None.Last := 0;
  BeginFog(None);
end;

procedure TScenePainter.DrawBackdrop(Texture: TSceneTexture; const Left, Top, Right, Bottom,
  Width, Height: Double; Opacity: Single);
begin
  if Texture.PixelWidth = 0 then Exit;
  glUseProgram(FBackdropProgram);
  PrepareImage(Texture);
  glUniform1i(glGetUniformLocation(FBackdropProgram, 'image'), 0);
  glUniform1f(glGetUniformLocation(FBackdropProgram, 'opacity'), Opacity);
  glUniform4f(glGetUniformLocation(FBackdropProgram, 'plain'), 0, 0, 0, 0);
  glUniform2f(glGetUniformLocation(FBackdropProgram, 'times'), Width, Height);
  FillPart(Left, Top, Right, Bottom);
  glBindTexture(GL_TEXTURE_2D, 0);
end;

procedure TScenePainter.FillPart(const Left, Top, Right, Bottom: Double);
begin
  glUniform4f(glGetUniformLocation(FBackdropProgram, 'corners'), Left, Top, Right, Bottom);
  glDisable(GL_DEPTH_TEST);
  glDepthMask(0);
  glBindVertexArray(FSkyArray);
  glDrawArrays(GL_TRIANGLES, 0, 6);
  glDepthMask(1);
  glEnable(GL_DEPTH_TEST);
end;

procedure TScenePainter.DrawFrame(OnlyLine: Boolean; Opacity: Single);
var
  Left, Top, Right, Bottom, Across, Down: Double;

  procedure Fill(X1, Y1, X2, Y2: Double);
  begin
    if (X2 - X1 > 1e-6) and (Y2 - Y1 > 1e-6) then
      FillPart(X1, Y1, X2, Y2);
  end;

begin
  if (FCamera.Ratio <= 0) or FCasting or FWalking then Exit;
  FCamera.GetFrame(Left, Top, Right, Bottom, OnlyLine);
  Left := EnsureRange(Left / FCamera.ViewWidth, 0, 1);
  Right := EnsureRange(Right / FCamera.ViewWidth, 0, 1);
  Top := EnsureRange(Top / FCamera.ViewHeight, 0, 1);
  Bottom := EnsureRange(Bottom / FCamera.ViewHeight, 0, 1);
  glUseProgram(FBackdropProgram);
  glUniform1i(glGetUniformLocation(FBackdropProgram, 'image'), 0);
  glUniform4f(glGetUniformLocation(FBackdropProgram, 'plain'), Ord(OnlyLine), 0, 0, 1);
  glUniform1f(glGetUniformLocation(FBackdropProgram, 'opacity'), Opacity);
  if OnlyLine then
  begin
    { One pixel }
    Across := 1 / FCamera.ViewWidth;
    Down := 1 / FCamera.ViewHeight;
    Fill(Left, Top, Right, Top + Down);
    Fill(Left, Bottom - Down, Right, Bottom);
    Fill(Left, Top + Down, Left + Across, Bottom - Down);
    Fill(Right - Across, Top + Down, Right, Bottom - Down);
    Exit;
  end;
  Fill(0, 0, 1, Top);
  Fill(0, Bottom, 1, 1);
  Fill(0, Top, Left, Bottom);
  Fill(Right, Top, 1, Bottom);
end;

procedure TScenePainter.BeginCut(const Point, Normal: TVector3);
begin
  if FCuts.Count < Length(FCuts.Points) then
  begin
    FCuts.Points[FCuts.Count] := Point;
    FCuts.Normals[FCuts.Count] := Normal;
  end;
  Inc(FCuts.Count);
end;

procedure TScenePainter.EndCut;
begin
  FCuts.Count := Max(FCuts.Count - 1, 0);
end;

procedure TScenePainter.SendCuts(const Spots: TSceneSpots; const From: TVector3);
var
  I: Integer;
begin
  for I := 0 to High(Spots.Cuts) do
    if I < FCuts.Count then
      glUniform4f(Spots.Cuts[I], FCuts.Normals[I].X, FCuts.Normals[I].Y, FCuts.Normals[I].Z,
        Dot3(Sub3(From, FCuts.Points[I]), FCuts.Normals[I]))
    else
      glUniform4f(Spots.Cuts[I], 0, 0, 0, 1);
end;

procedure TScenePainter.ClipCuts(Use: Boolean);
var
  I: Integer;
begin
  for I := 0 to Min(FCuts.Count, Length(FCuts.Points)) - 1 do
    if Use then
      glEnable(GL_CLIP_DISTANCE0 + I)
    else
      glDisable(GL_CLIP_DISTANCE0 + I);
end;

procedure TScenePainter.EndPicture;
begin
  glBindVertexArray(0);
  glUseProgram(0);
  FCamera := nil;
end;

{ Tells the sky where each place of the picture looks to. }
procedure TScenePainter.SendWays(AProgram: Cardinal; Around: Boolean);
var
  Middle, ToRight, ToTop, Eye, Forward: TVector3;
  High: Double;
  Parallel: Boolean;
begin
  FCamera.GetEdges(Middle, ToRight, ToTop);
  Eye := FCamera.Eye;
  Forward := FCamera.Forward;
  Parallel := FCamera.Projection = pkParallel;
  if Parallel and Around then
  begin
    { In a parallel projection one would only see one spot of it. SketchUp shows it as with
      perspective then, always with the same angle. }
    Parallel := False;
    High := Length3(ToTop);
    ToRight := Scale3(ToRight, Tan(DegToRad(17.5)) / High);
    ToTop := Scale3(ToTop, Tan(DegToRad(17.5)) / High);
  end
  else if Parallel then
    Eye := Add3(Eye, Middle)
  else
    Forward := Add3(Forward, Middle);
  SendVector(AProgram, 'forward', Forward);
  SendVector(AProgram, 'toRight', ToRight);
  SendVector(AProgram, 'toTop', ToTop);
  SendVector(AProgram, 'eye', Eye);
  glUniform1f(glGetUniformLocation(AProgram, 'parallel'), Ord(Parallel));
end;

procedure TScenePainter.CoverPicture;
begin
  glDisable(GL_DEPTH_TEST);
  glDepthMask(0);
  glBindVertexArray(FSkyArray);
  glDrawArrays(GL_TRIANGLES, 0, 3);
  glDepthMask(1);
  glEnable(GL_DEPTH_TEST);
end;

procedure TScenePainter.DrawAround(Texture: TSceneTexture; Turn: Double);
begin
  if Texture.PixelWidth = 0 then Exit;
  glUseProgram(FAroundProgram);
  SendWays(FAroundProgram, True);
  PrepareImage(Texture);
  glUniform1i(glGetUniformLocation(FAroundProgram, 'image'), 0);
  glUniform1f(glGetUniformLocation(FAroundProgram, 'turn'), Turn / 360);
  glUniform1f(glGetUniformLocation(FAroundProgram, 'power'), 0);
  CoverPicture;
  glBindTexture(GL_TEXTURE_2D, 0);
end;

procedure TScenePainter.DrawAround(Light: TSceneLight; Turn, Power: Double);
begin
  if Light.Picture = nil then Exit;
  glUseProgram(FAroundProgram);
  SendWays(FAroundProgram, True);
  glActiveTexture(GL_TEXTURE0);
  Adopt(Light);
  Light.SendTexture;
  glUniform1i(glGetUniformLocation(FAroundProgram, 'image'), 0);
  glUniform1f(glGetUniformLocation(FAroundProgram, 'turn'), Turn / 360);
  glUniform1f(glGetUniformLocation(FAroundProgram, 'power'), Max(Power, 1e-6));
  CoverPicture;
  glBindTexture(GL_TEXTURE_2D, 0);
end;

{ Without light it only tells that there is none. }
procedure TScenePainter.LightAround(Light: TSceneLight; Turn, Power: Double);
var
  IsLit: Boolean;
begin
  IsLit := (Light <> nil) and (Light.Picture <> nil);
  glUseProgram(FMeshProgram);
  { As for the shadows, they never share the place of another picture. }
  glUniform1i(glGetUniformLocation(FMeshProgram, 'levels'), 7);
  glUniform1i(glGetUniformLocation(FMeshProgram, 'glowing'), 8);
  SendVector(FMeshProgram, 'gaze', FCamera.Forward);
  glUniform3f(glGetUniformLocation(FMeshProgram, 'glow'), Max(Power, 1e-6) * Ord(IsLit),
    Turn / 360, Ord(FCamera.Projection = pkParallel));
  if IsLit then
  begin
    if Light.FLayers = nil then
    begin
      Light.FLayers := TSceneLightLayers.Create;
      Light.FLayers.FPicture := Light.Picture;
    end;
    Adopt(Light);
    Adopt(Light.FLayers);
    glActiveTexture(GL_TEXTURE7);
    Light.FLayers.SendTexture;
    glActiveTexture(GL_TEXTURE8);
    Light.SendTexture;
  end
  else
  begin
    glActiveTexture(GL_TEXTURE7);
    glBindTexture(GL_TEXTURE_2D_ARRAY, 0);
    glActiveTexture(GL_TEXTURE8);
    glBindTexture(GL_TEXTURE_2D, 0);
  end;
  glActiveTexture(GL_TEXTURE0);
end;

procedure TScenePainter.DrawBackground(const Background: TSceneBackground);
begin
  glUseProgram(FSkyProgram);
  SendWays(FSkyProgram);
  SendColor(FSkyProgram, 'ground', Background.GroundColor);
  if Background.ShowSky then
  begin
    SendColor(FSkyProgram, 'sky', Background.SkyColor);
    SendColor(FSkyProgram, 'horizon', Background.HorizonColor);
    glUniform1f(glGetUniformLocation(FSkyProgram, 'haze'), Background.GroundHaze);
  end
  else
  begin
    SendColor(FSkyProgram, 'sky', Background.GroundColor);
    SendColor(FSkyProgram, 'horizon', Background.GroundColor);
    glUniform1f(glGetUniformLocation(FSkyProgram, 'haze'), 0);
  end;
  CoverPicture;
end;

procedure TScenePainter.SendMatrix(AProgram: Cardinal; Item: TSceneItem);
var
  Matrix: TMatrix4;
begin
  Matrix := FCamera.RelativeMatrix;
  glUniformMatrix4fv(glGetUniformLocation(AProgram, 'matrix'), 1, 0, @Matrix[0]);
  SendVector(AProgram, 'offset', Sub3(Item.FOrigin, FCamera.Eye));
end;

procedure TScenePainter.SendPlace(const Spots: TSceneSpots; Item: TSceneItem;
  const Place: TPlace3);
var
  Matrix: TMatrix4;
  Columns: array[0..8] of Single;
  Origin: TVector3;

  procedure Put(Index: Integer; const V: TVector3);
  begin
    Columns[Index] := V.X;
    Columns[Index + 1] := V.Y;
    Columns[Index + 2] := V.Z;
  end;

begin
  Matrix := FCamera.RelativeMatrix;
  glUniformMatrix4fv(Spots.Matrix, 1, 0, @Matrix[0]);
  Put(0, Place.X);
  Put(3, Place.Y);
  Put(6, Place.Z);
  glUniformMatrix3fv(Spots.Place, 1, 0, @Columns[0]);
  Origin := Sub3(PlacePoint(Place, Item.FOrigin), FCamera.Eye);
  glUniform3f(Spots.Offset, Origin.X, Origin.Y, Origin.Z);
  if Spots.Turn < 0 then Exit;
  { The normals of a mesh that is slanted there }
  Put(0, Cross3(Place.Y, Place.Z));
  Put(3, Cross3(Place.Z, Place.X));
  Put(6, Cross3(Place.X, Place.Y));
  glUniformMatrix3fv(Spots.Turn, 1, 0, @Columns[0]);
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
  if FFirsts <> nil then
    glMultiDrawArrays(GL_TRIANGLES, @FFirsts[0], @FCounts[0], Length(FFirsts))
  else
    glDrawArrays(GL_TRIANGLES, 0, Item.FCount);
end;

procedure TScenePainter.DrawMesh(Mesh: TSceneMesh; BackColor: TColor; Hides: Boolean);
var
  Look: TSceneLook;
begin
  Look := NewLook;
  Look.BackColor := BackColor;
  Look.Hides := Hides;
  DrawMesh(Mesh, Look);
end;

procedure TScenePainter.DrawMesh(Mesh: TSceneMesh; const Look: TSceneLook;
  const Firsts, Counts: TArray<Integer>);
begin
  if Firsts = nil then Exit;
  FFirsts := Firsts;
  FCounts := Counts;
  try
    DrawMesh(Mesh, Look);
  finally
    FFirsts := nil;
    FCounts := nil;
  end;
end;

procedure TScenePainter.DrawMesh(Mesh: TSceneMesh; const Look: TSceneLook);
var
  Light: TVector3;
  Mirrored, Covered: Boolean;

  procedure Send(Spot: Integer; Color: TColor);
  begin
    if Color = clNone then
    begin
      glUniform4f(Spot, 0, 0, 0, 0);
      Exit;
    end;
    Color := ColorToRGB(Color);
    glUniform4f(Spot, (Color and $FF) / 255, (Color shr 8 and $FF) / 255,
      (Color shr 16 and $FF) / 255, 1);
  end;

begin
  if Mesh.Count = 0 then Exit;
  if FCasting then
  begin
    CastMesh(Mesh, Look);
    Exit;
  end;
  if FWalking then
  begin
    WalkMesh(Mesh, Look);
    Exit;
  end;
  Covered := (Look.Texture <> nil) and (Look.Texture.PixelWidth > 0);
  glUseProgram(FMeshProgram);
  SendPlace(FMeshSpots, Mesh, Look.Place);
  { It comes from the camera. A face that looks there is brighter than its color, and one
    that is seen from the side has less than half of it, as in SketchUp. }
  Light := Scale3(FCamera.Forward, -1);
  glUniform3f(FMeshSpots.Light, Light.X, Light.Y, Light.Z);
  Send(FMeshSpots.Paint, Look.Color);
  Send(FMeshSpots.Back, Look.BackColor);
  glUniform2f(FMeshSpots.Fade, EnsureRange(Look.Fade, 0, 1), EnsureRange(Look.Opacity, 0, 1));
  { In a mirror the corners go the other way round. }
  Mirrored := PlaceSize(Look.Place) < 0;
  glUniform1f(FMeshSpots.Flip, Ord(Mirrored));
  glUniform1f(FMeshSpots.UsesImage, Ord(Covered));
  glUniform1f(FMeshSpots.Shaded, Ord(Look.Shaded) * (1 + Ord(Look.Real)));
  glUniform2f(FMeshSpots.Surface, EnsureRange(Look.Metal, 0, 1), EnsureRange(Look.Rough, 0, 1));
  glUniform1f(FMeshSpots.InSun, Ord(Look.InSun) * (2 - Ord(Look.Receives)));
  glUniform1f(FMeshSpots.Net, Ord(Look.Net) * FPixelScale);
  glUniform1i(FMeshSpots.Image, 0);
  if Covered then PrepareImage(Look.Texture);
  SendCuts(FMeshSpots, FCamera.Eye);
  CullBack(Look);
  { Lines on the edge of a face shall not sink into it. }
  PushBack(1);
  glDepthMask(Ord(Look.Hides));
  ClipCuts(True);
  DrawItem(Mesh);
  ClipCuts(False);
  glDepthMask(1);
  glDisable(GL_POLYGON_OFFSET_FILL);
  glDisable(GL_CULL_FACE);
  if Covered then
    glBindTexture(GL_TEXTURE_2D, 0);
end;

{ A line in a face is rounded in another way than the face, by a few steps of the depth
  buffer. The steps are tiny without perspective, and grow with the distance with it. The
  first number is for faces that come nearer from the line on: they leave half a point of
  the half of its width that is over them, like SketchUp. }
procedure TScenePainter.PushBack(Amount: Single);
var
  Slope: Single;
begin
  glEnable(GL_POLYGON_OFFSET_FILL);
  Slope := Amount * FPixelScale / 2;
  if FCamera.Projection = pkParallel then
    glPolygonOffset(Slope, Amount * 16)
  else
    glPolygonOffset(Slope, Amount * 3);
end;

procedure TScenePainter.CullBack(const Look: TSceneLook);
begin
  if Look.HasBack then Exit;
  glEnable(GL_CULL_FACE);
  { In a mirror the corners go the other way round. }
  if PlaceSize(Look.Place) < 0 then
    glCullFace(GL_FRONT)
  else
    glCullFace(GL_BACK);
end;

{ Shadows }

procedure TScenePainter.Adopt(Item: TSceneItem);
begin
  if Item.FPainter = Self then Exit;
  if Item.FPainter <> nil then
    raise ESceneError.Create('Another view draws this already.');
  Item.FPainter := Self;
  FItems.Add(Item);
end;

procedure TScenePainter.PrepareImage(Texture: TSceneTexture);
begin
  glActiveTexture(GL_TEXTURE0);
  Adopt(Texture);
  Texture.SendTexture;
end;

{ False when lines are plain }
function TScenePainter.PrepareStrokes(Strokes: TSceneStrokes): Boolean;
var
  I: Integer;
begin
  Result := (Strokes <> nil) and not Strokes.IsEmpty;
  if not Result then
  begin
    glUniform4f(FStrokeSpot, 0, 1, 0, 1);
    Exit;
  end;
  if (Strokes.FPainter <> nil) and (Strokes.FPainter <> Self) then
    raise ESceneError.Create('Another view draws this already.');
  glActiveTexture(GL_TEXTURE0);
  if Strokes.FPainter = nil then
  begin
    Strokes.FPainter := Self;
    FItems.Add(Strokes);
  end;
  Strokes.SendTexture;
  glUniform1i(FLineSpots.Image, 0);
  glUniform4f(FStrokeSpot, Strokes.FThick, Strokes.FVariants,
    Length(Strokes.FLengths), Strokes.FHigh);
  glUniform2f(FLightSpot, Strokes.FLeast, Strokes.FFull);
  for I := 0 to High(Strokes.FLengths) do
    glUniform1f(FLengthSpots[I], Strokes.FLengths[I]);
end;

{ Turns the box so that the sun looks along its depth, and makes it 2 wide, high and deep }
procedure TScenePainter.FitSun;
var
  Ways: array[0..2] of TVector3;
  I, J: Integer;
  P: TVector3;
  Low, High, Value, Half: Double;
begin
  Ways[2] := FSun.Direction;
  Ways[0] := Cross3(Vector3(0, 0, 1), Ways[2]);
  if Length3(Ways[0]) < 1e-6 then Ways[0] := Vector3(1, 0, 0);
  Ways[0] := Normalize3(Ways[0]);
  Ways[1] := Cross3(Ways[2], Ways[0]);
  { What is far away has the greater depth. }
  Ways[2] := Scale3(Ways[2], -1);
  FMaps[0].Center := Vector3(0, 0, 0);
  FMaps[0].Pixel := 0;
  for I := 0 to 2 do
  begin
    Low := MaxDouble;
    High := -MaxDouble;
    for J := 0 to 7 do
    begin
      P := FSunBox.Min;
      if J and 1 <> 0 then P.X := FSunBox.Max.X;
      if J and 2 <> 0 then P.Y := FSunBox.Max.Y;
      if J and 4 <> 0 then P.Z := FSunBox.Max.Z;
      Value := Dot3(P, Ways[I]);
      Low := Min(Low, Value);
      High := Max(High, Value);
    end;
    { Some room, also for a box without a height }
    Half := (High - Low) * 0.505 + FSunBox.Radius * 0.001 + 1e-6;
    FMaps[0].Center := Add3(FMaps[0].Center, Scale3(Ways[I], (High + Low) / 2));
    FMaps[0].Rows[I] := Scale3(Ways[I], 1 / Half);
    if I = 2 then Break;
    FMaps[0].Pixel := Max(FMaps[0].Pixel, Half * 2 / FShadowSide);
    FMaps[0].Low[I] := (High + Low) / 2 - Half;
    FMaps[0].High[I] := (High + Low) / 2 + Half;
  end;
end;

{ As OpenGL wants them }
procedure PutRows(const Map: TSunMap; out Columns: array of Single);
var
  I: Integer;
begin
  for I := 0 to 2 do
  begin
    Columns[I] := Map.Rows[I].X;
    Columns[I + 3] := Map.Rows[I].Y;
    Columns[I + 6] := Map.Rows[I].Z;
  end;
end;

procedure TScenePainter.SendSun(AProgram: Cardinal; Lit: Boolean);


  function Spot(const Name: AnsiString): Integer;
  begin
    Result := glGetUniformLocation(AProgram, PAnsiChar(Name));
  end;

  { After the pictures of a mesh, and after the one with the distances }
  function UnitOf(Map: Integer): Integer;
  begin
    Result := 1 + Map + Ord(Map > 1);
  end;

  procedure SendMap(const Map: TSunMap; const Rows, Offset, Pixel: AnsiString);
  var
    Columns: array[0..8] of Single;
  begin
    glUniform1f(Spot(Pixel), Map.Pixel * Ord(Map.Filled));
    if not Map.Filled then Exit;
    PutRows(Map, Columns);
    glUniformMatrix3fv(Spot(Rows), 1, 0, @Columns[0]);
    SendVector(AProgram, Offset, Sub3(FCamera.Eye, Map.Center));
  end;

var
  I: Integer;
  Number: AnsiString;
begin
  glUseProgram(AProgram);
  { They never share the place of the other picture, even when nothing reads them. }
  glUniform1i(Spot('map'), UnitOf(0));
  for I := 1 to NearMaps do
    glUniform1i(Spot('near' + AnsiChar(Ord('0') + I - 1)), UnitOf(I));
  for I := NearMaps downto 0 do
  begin
    glActiveTexture(GL_TEXTURE0 + UnitOf(I));
    glBindTexture(GL_TEXTURE_2D, FMaps[I].Texture * Ord(Lit and FMaps[I].Filled));
  end;
  glActiveTexture(GL_TEXTURE0);
  if not Lit then
  begin
    glUniform4f(Spot('sunny'), 0, 0, 0, 0);
    Exit;
  end;
  glUniform4f(Spot('sunny'), 1, FSun.Light * Ord(FSun.Direction.Z > 0), FSun.Dark,
    Ord(FMaps[0].Filled and (FSun.OnFaces or (AProgram = FGroundProgram))));
  SendVector(AProgram, 'sun', FSun.Direction);
  SendMap(FMaps[0], 'toMap', 'mapOffset', 'mapPixel');
  for I := 1 to NearMaps do
  begin
    Number := '[' + AnsiChar(Ord('0') + I - 1) + ']';
    SendMap(FMaps[I], 'toNear' + Number, 'nearOffset' + Number, 'nearPixel' + Number);
  end;
end;

function TScenePainter.BeginShadows(const Sun: TSceneSun; const Box: TBox3;
  Version: Integer): Boolean;

  function IsSame(const A, B: TVector3): Boolean;
  begin
    Result := (A.X = B.X) and (A.Y = B.Y) and (A.Z = B.Z);
  end;

begin
  Result := Box.Filled and (Sun.Direction.Z > 0) and not (FMaps[0].Filled and
    (Version = FSunVersion) and IsSame(Sun.Direction, FSun.Direction) and
    IsSame(Box.Min, FSunBox.Min) and IsSame(Box.Max, FSunBox.Max));
  FSun := Sun;
  if not Box.Filled or (Sun.Direction.Z <= 0) then FMaps[0].Filled := False;
  if not Result then
  begin
    SendSun(FMeshProgram, True);
    Exit;
  end;
  FSunBox := Box;
  FSunVersion := Version;
  ForgetMaps;
  BeginMap(0);
end;

procedure TScenePainter.LightBySun(const Sun: TSceneSun);
begin
  FSun := Sun;
  ForgetMaps;
  SendSun(FMeshProgram, True);
end;

procedure TScenePainter.ForgetMaps;
var
  I: Integer;
begin
  for I := 0 to NearMaps do FMaps[I].Filled := False;
end;

{ What is seen is cut into slices, each one so many times as far away as the one before.
  Their maps cover them as the sun sees them. They end where the map of everything is fine
  enough. False when there is nothing to do for this one. }
function TScenePainter.FitNear(Index: Integer; out Map: TSunMap): Boolean;
const
  { How many times as far away as its beginning the last slice ends at most }
  MostTimes = 400;
  { How far a slice goes when there are enough of them }
  SliceTimes = 3.5;
  { A map that is hardly finer is not worth it. }
  Finer = 0.7;
var
  Ways: array[0..1] of TVector3;
  Middle, ToRight, ToTop, P: TVector3;
  First, Last, Depth, Fine, Value: Double;
  I, J, Slices: Integer;
  Inside, Flat: Boolean;

  procedure Reach(const P: TVector3);
  var
    Depth: Double;
  begin
    Depth := FCamera.DepthOf(P);
    First := Min(First, Depth);
    Last := Max(Last, Depth);
  end;

begin
  Result := False;
  Map := FMaps[Index];
  Flat := FCamera.Projection = pkParallel;
  { Everything that can have a shadow, which also falls on the ground }
  First := MaxDouble;
  Last := -MaxDouble;
  for I := 0 to 7 do
  begin
    P := FSunBox.Min;
    if I and 1 <> 0 then P.X := FSunBox.Max.X;
    if I and 2 <> 0 then P.Y := FSunBox.Max.Y;
    if I and 4 <> 0 then P.Z := FSunBox.Max.Z;
    Reach(P);
    if P.Z > 0 then Reach(Sub3(P, Scale3(FSun.Direction, P.Z / Max(FSun.Direction.Z, 1e-3))));
  end;
  FCamera.GetEdges(Middle, ToRight, ToTop);
  { The size of a pixel of the picture, with perspective at distance 1 }
  Fine := 2 * Length3(ToTop) / Max(FCamera.ViewHeight, 1);
  if Flat then
  begin
    if (Index > 1) or (Fine >= FMaps[0].Pixel) then Exit;
  end
  else
  begin
    Last := Min(Last, FMaps[0].Pixel / Fine);
    if Last <= Max(First, 0) then Exit;
    Inside := First < Last / MostTimes;
    if Inside then First := Last / MostTimes;
    Slices := EnsureRange(Ceil(Ln(Last / First) / Ln(SliceTimes)), 1, NearMaps);
    if Index > Slices then Exit;
    Value := Power(Last / First, 1 / Slices);
    Last := First * Power(Value, Index);
    First := Last / Value;
    { What is nearer than that is in the first one, too. }
    if Inside and (Index = 1) then First := 0;
  end;
  for I := 0 to 1 do
  begin
    Ways[I] := Normalize3(FMaps[0].Rows[I]);
    Map.Low[I] := MaxDouble;
    Map.High[I] := -MaxDouble;
  end;
  for J := 0 to 7 do
  begin
    Depth := First;
    if J and 1 <> 0 then Depth := Last;
    Value := Depth;
    if Flat then Value := 1;
    P := Add3(FCamera.Eye, Scale3(FCamera.Forward, Depth));
    P := Add3(P, Scale3(Middle, Value));
    P := Add3(P, Scale3(ToRight, Value * ((J and 2) - 1)));
    P := Add3(P, Scale3(ToTop, Value * ((J and 4) div 2 - 1)));
    for I := 0 to 1 do
    begin
      Map.Low[I] := Min(Map.Low[I], Dot3(P, Ways[I]));
      Map.High[I] := Max(Map.High[I], Dot3(P, Ways[I]));
    end;
  end;
  Map.Pixel := 0;
  for I := 0 to 1 do
  begin
    Map.Low[I] := Max(Map.Low[I], FMaps[0].Low[I]);
    Map.High[I] := Min(Map.High[I], FMaps[0].High[I]);
    if Map.Low[I] >= Map.High[I] then Exit;
    Map.Pixel := Max(Map.Pixel, (Map.High[I] - Map.Low[I]) / FShadowSide);
  end;
  Result := Map.Pixel < FMaps[0].Pixel * Finer;
end;

function TScenePainter.BeginNearShadows: Boolean;
const
  { A map goes on around what is seen, so that not every move needs a new one. }
  Room = 0.1;
  { It stays until one that fits would be so much finer. }
  TooCoarse = 1.8;
var
  Map: TSunMap;
  I, J: Integer;
  Half: Double;
  Fits, Forgotten: Boolean;
begin
  Result := False;
  if FCasting then Exit;
  Forgotten := False;
  for I := 1 to NearMaps do
  begin
    if not FMaps[0].Filled or not FitNear(I, Map) then
    begin
      Forgotten := Forgotten or FMaps[I].Filled;
      FMaps[I].Filled := False;
      Continue;
    end;
    Fits := FMaps[I].Filled and (FMaps[I].Pixel < Map.Pixel * TooCoarse);
    for J := 0 to 1 do
      Fits := Fits and (Map.Low[J] >= FMaps[I].Low[J]) and (Map.High[J] <= FMaps[I].High[J]);
    if Fits then Continue;
    { As deep as the other one, for what throws its shadow from far away }
    Map.Center := Scale3(FMaps[0].Rows[2], Dot3(FMaps[0].Center, FMaps[0].Rows[2]) /
      Dot3(FMaps[0].Rows[2], FMaps[0].Rows[2]));
    Map.Rows[2] := FMaps[0].Rows[2];
    Map.Pixel := 0;
    for J := 0 to 1 do
    begin
      Half := (Map.High[J] - Map.Low[J]) * (0.5 + Room);
      Map.Rows[J] := Normalize3(FMaps[0].Rows[J]);
      Map.Center := Add3(Map.Center, Scale3(Map.Rows[J], (Map.High[J] + Map.Low[J]) / 2));
      Map.Rows[J] := Scale3(Map.Rows[J], 1 / Half);
      Map.Low[J] := (Map.High[J] + Map.Low[J]) / 2 - Half;
      Map.High[J] := Map.Low[J] + Half * 2;
      Map.Pixel := Max(Map.Pixel, Half * 2 / FShadowSide);
    end;
    FMaps[I] := Map;
    BeginMap(I);
    Exit(True);
  end;
  if Forgotten then SendSun(FMeshProgram, True);
end;

function TScenePainter.CanCast(const Center: TVector3; Radius: Double): Boolean;
var
  I: Integer;
  Way: TVector3;
begin
  Way := Sub3(Center, FMaps[FMap].Center);
  for I := 0 to 1 do
    if Abs(Dot3(Way, FMaps[FMap].Rows[I])) > 1 + Radius * Length3(FMaps[FMap].Rows[I]) then
      Exit(False);
  Result := True;
end;

procedure TScenePainter.BeginMap(Index: Integer);
const
  WantedSide = 4096;
begin
  FMap := Index;
  FTarget := 0;
  glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, @FTarget);
  if FMaps[Index].Texture = 0 then
  begin
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, @FShadowSide);
    FShadowSide := Min(FShadowSide, WantedSide);
    glGenTextures(1, @FMaps[Index].Texture);
    glBindTexture(GL_TEXTURE_2D, FMaps[Index].Texture);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT24, FShadowSide, FShadowSide, 0,
      GL_DEPTH_COMPONENT, GL_UNSIGNED_INT, nil);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_MODE, GL_COMPARE_REF_TO_TEXTURE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_FUNC, GL_LEQUAL);
    glBindTexture(GL_TEXTURE_2D, 0);
  end;
  if FShadowBuffer = 0 then glGenFramebuffers(1, @FShadowBuffer);
  glBindFramebuffer(GL_FRAMEBUFFER, FShadowBuffer);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D,
    FMaps[Index].Texture, 0);
  glDrawBuffer(GL_NONE);
  glReadBuffer(GL_NONE);
  if glCheckFramebufferStatus(GL_FRAMEBUFFER) <> GL_FRAMEBUFFER_COMPLETE then
  begin
    glBindFramebuffer(GL_FRAMEBUFFER, FTarget);
    raise ESceneError.Create('This graphics card cannot draw shadows.');
  end;
  if Index = 0 then FitSun;
  glViewport(0, 0, FShadowSide, FShadowSide);
  glDepthMask(1);
  glClear(GL_DEPTH_BUFFER_BIT);
  glEnable(GL_POLYGON_OFFSET_FILL);
  glPolygonOffset(1, 1);
  { What is before or behind the map still throws its shadow into it. }
  glEnable(GL_DEPTH_CLAMP);
  FCasting := True;
end;

procedure TScenePainter.EndShadows;
begin
  if not FCasting then Exit;
  FCasting := False;
  FMaps[FMap].Filled := True;
  KeepDepth;
  glDisable(GL_POLYGON_OFFSET_FILL);
  glBindFramebuffer(GL_FRAMEBUFFER, FTarget);
  glViewport(0, 0, FWidth, FHeight);
  SendSun(FMeshProgram, True);
end;

procedure TScenePainter.CastMesh(Mesh: TSceneMesh; const Look: TSceneLook);
const
  { What lets more light through throws no shadow, as in SketchUp. }
  LeastOpacity = 0.6999;
var
  Columns: array[0..8] of Single;
  Origin: TVector3;
  Covered: Boolean;
begin
  if Look.Opacity < LeastOpacity then Exit;
  glUseProgram(FCastProgram);
  SendPlace(FCastSpots, Mesh, Look.Place);
  Origin := Sub3(PlacePoint(Look.Place, Mesh.FOrigin), FMaps[FMap].Center);
  glUniform3f(FCastSpots.Offset, Origin.X, Origin.Y, Origin.Z);
  PutRows(FMaps[FMap], Columns);
  glUniformMatrix3fv(glGetUniformLocation(FCastProgram, 'toMap'), 1, 0, @Columns[0]);
  Covered := (Look.Texture <> nil) and (Look.Texture.PixelWidth > 0) and
    Look.Texture.HasHoles;
  glUniform1f(FCastSpots.UsesImage, Ord(Covered));
  glUniform1i(FCastSpots.Image, 0);
  if Covered then PrepareImage(Look.Texture);
  SendCuts(FCastSpots, FMaps[FMap].Center);
  { The other side can have other holes. }
  CullBack(Look);
  ClipCuts(True);
  DrawItem(Mesh);
  ClipCuts(False);
  glDisable(GL_CULL_FACE);
  if Covered then glBindTexture(GL_TEXTURE_2D, 0);
end;

{ Corners }

function TScenePainter.PrepareWalk(Width, Height: Integer): Boolean;

  procedure Prepare(Index: Integer; Inside, Format: Integer);
  begin
    if FWalkPictures[Index] = 0 then glGenTextures(1, @FWalkPictures[Index]);
    glBindTexture(GL_TEXTURE_2D, FWalkPictures[Index]);
    glTexImage2D(GL_TEXTURE_2D, 0, Inside, Width, Height, 0, Format, GL_FLOAT, nil);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glBindTexture(GL_TEXTURE_2D, 0);
  end;

begin
  Result := True;
  if (Width = FWalkWidth) and (Height = FWalkHeight) then Exit;
  FWalkWidth := Width;
  FWalkHeight := Height;
  if Width = 0 then
  begin
    glDeleteTextures(2, @FWalkPictures[0]);
    glDeleteFramebuffers(1, @FWalkBuffer);
    glDeleteRenderbuffers(1, @FWalkDepth);
    FillChar(FWalkPictures, SizeOf(FWalkPictures), 0);
    FWalkBuffer := 0;
    FWalkDepth := 0;
    Exit;
  end;
  Prepare(0, GL_RGBA32F, GL_RGBA);
  Prepare(1, GL_RG32F, GL_RG);
  if FWalkBuffer = 0 then glGenFramebuffers(1, @FWalkBuffer);
  if FWalkDepth = 0 then glGenRenderbuffers(1, @FWalkDepth);
  glBindRenderbuffer(GL_RENDERBUFFER, FWalkDepth);
  glRenderbufferStorageMultisample(GL_RENDERBUFFER, 0, GL_DEPTH_COMPONENT24, Width, Height);
  glBindRenderbuffer(GL_RENDERBUFFER, 0);
  glBindFramebuffer(GL_FRAMEBUFFER, FWalkBuffer);
  glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, FWalkDepth);
  for Width := 1 downto 0 do
  begin
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
      FWalkPictures[Width], 0);
    Result := Result and
      (glCheckFramebufferStatus(GL_FRAMEBUFFER) = GL_FRAMEBUFFER_COMPLETE);
  end;
  glBindFramebuffer(GL_FRAMEBUFFER, FTarget);
  if not Result then PrepareWalk(0, 0);
end;

{ Without Shown it only tells that there are no dark corners. }
procedure TScenePainter.SendCorners(AProgram: Cardinal; Shown: Boolean);
var
  Middle, ToRight, ToTop, Start: TVector3;
  Columns: array[0..8] of Single;

  procedure Put(Index: Integer; const V: TVector3);
  begin
    Columns[Index] := V.X;
    Columns[Index + 1] := V.Y;
    Columns[Index + 2] := V.Z;
  end;

begin
  glUseProgram(AProgram);
  { As for the shadows, it never shares the place of another picture. }
  glUniform1i(glGetUniformLocation(AProgram, 'around'), 3);
  if not Shown then
  begin
    glUniform4f(glGetUniformLocation(AProgram, 'corner'), 0, 0, 0, 0);
    Exit;
  end;
  glUniform4f(glGetUniformLocation(AProgram, 'corner'), FCorners.Distance,
    EnsureRange(FCorners.Strength, 0, 1), Ord(FCamera.Projection = pkParallel), 1);
  SendVector(AProgram, 'ahead', FCamera.Forward);
  { From the lower left, in pixels }
  FCamera.GetEdges(Middle, ToRight, ToTop);
  Start := Sub3(Middle, Add3(ToRight, ToTop));
  if FCamera.Projection = pkPerspective then Start := Add3(Start, FCamera.Forward);
  Put(0, Scale3(ToRight, 2 / FWalkWidth));
  Put(3, Scale3(ToTop, 2 / FWalkHeight));
  Put(6, Start);
  glUniformMatrix3fv(glGetUniformLocation(AProgram, 'lens'), 1, 0, @Columns[0]);
  glUniform2f(glGetUniformLocation(AProgram, 'shrink'), FWalkWidth / FWidth,
    FWalkHeight / FHeight);
end;

function TScenePainter.BeginCorners(const Corners: TSceneCorners): Boolean;
const
  { More pixels than these cost much and show little. }
  MostPixels = 2500000;
var
  Part: Integer;
begin
  Result := False;
  if FCasting or FWalking or (Corners.Distance <= 0) or (Corners.Strength <= 0) then Exit;
  FCorners := Corners;
  FTarget := 0;
  glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, @FTarget);
  Part := 1;
  while Int64(FWidth div Part) * (FHeight div Part) > MostPixels do
    Inc(Part);
  if not PrepareWalk(Max(1, FWidth div Part), Max(1, FHeight div Part)) then Exit;
  glBindFramebuffer(GL_FRAMEBUFFER, FWalkBuffer);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
    FWalkPictures[0], 0);
  glViewport(0, 0, FWalkWidth, FWalkHeight);
  glDisable(GL_BLEND);
  glDepthMask(1);
  { Nothing is there. }
  glClearColor(0, 0, 0, 1e30);
  glClear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT);
  FWalking := True;
  Result := True;
end;

procedure TScenePainter.WalkMesh(Mesh: TSceneMesh; const Look: TSceneLook);
var
  Covered: Boolean;
begin
  { What one can see through makes nothing dark. }
  if Look.Opacity < 0.995 then Exit;
  glUseProgram(FWalkProgram);
  SendPlace(FWalkSpots, Mesh, Look.Place);
  SendVector(FWalkProgram, 'ahead', FCamera.Forward);
  glUniform1f(glGetUniformLocation(FWalkProgram, 'parallel'),
    Ord(FCamera.Projection = pkParallel));
  Covered := (Look.Texture <> nil) and (Look.Texture.PixelWidth > 0) and
    Look.Texture.HasHoles;
  glUniform1f(FWalkSpots.UsesImage, Ord(Covered));
  glUniform1i(FWalkSpots.Image, 0);
  if Covered then PrepareImage(Look.Texture);
  SendCuts(FWalkSpots, FCamera.Eye);
  CullBack(Look);
  ClipCuts(True);
  DrawItem(Mesh);
  ClipCuts(False);
  glDisable(GL_CULL_FACE);
  if Covered then glBindTexture(GL_TEXTURE_2D, 0);
end;

procedure TScenePainter.EndCorners;

  procedure Look(Picture: Cardinal);
  begin
    glActiveTexture(GL_TEXTURE3);
    glBindTexture(GL_TEXTURE_2D, Picture);
    glActiveTexture(GL_TEXTURE0);
  end;

begin
  if not FWalking then Exit;
  FWalking := False;
  Look(0);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
    FWalkPictures[1], 0);
  SendCorners(FCornerProgram, True);
  Look(FWalkPictures[0]);
  glDisable(GL_DEPTH_TEST);
  glDepthMask(0);
  glBindVertexArray(FSkyArray);
  glDrawArrays(GL_TRIANGLES, 0, 3);
  glDepthMask(1);
  glEnable(GL_DEPTH_TEST);
  glEnable(GL_BLEND);
  glBindFramebuffer(GL_FRAMEBUFFER, FTarget);
  glViewport(0, 0, FWidth, FHeight);
  Look(FWalkPictures[1]);
  SendCorners(FMeshProgram, True);
end;

procedure TScenePainter.DrawGroundShadows(Hides: Boolean; Ground: TColor);
var
  Matrix: TMatrix4;
  X, Y, Z, Way: Double;
  Low, High: TVector3;
  I: Integer;
const
  { The ground that hides something goes on for so many times the size of the model. }
  Around = 10;
begin
  if FCasting or FWalking or not FMaps[0].Filled or
    (FSun.Direction.Z <= 0) or (FSunBox.Max.Z <= 0) then Exit;
  Low := Vector3(MaxDouble, MaxDouble, 0);
  High := Vector3(-MaxDouble, -MaxDouble, 0);
  for I := 0 to 7 do
  begin
    X := FSunBox.Min.X;
    Y := FSunBox.Min.Y;
    Z := Max(FSunBox.Min.Z, 0);
    if I and 1 <> 0 then X := FSunBox.Max.X;
    if I and 2 <> 0 then Y := FSunBox.Max.Y;
    if I and 4 <> 0 then Z := FSunBox.Max.Z;
    Way := Z / Max(FSun.Direction.Z, 1e-3);
    X := X - FSun.Direction.X * Way;
    Y := Y - FSun.Direction.Y * Way;
    Low := Vector3(Min(Low.X, X), Min(Low.Y, Y), 0);
    High := Vector3(Max(High.X, X), Max(High.Y, Y), 0);
  end;
  Way := Length3(Sub3(High, Low)) * Around;
  Low := Sub3(Low, Vector3(Way, Way, 0));
  High := Add3(High, Vector3(Way, Way, 0));
  SendSun(FGroundProgram, True);
  Matrix := FCamera.RelativeMatrix;
  glUniformMatrix4fv(glGetUniformLocation(FGroundProgram, 'matrix'), 1, 0, @Matrix[0]);
  SendVector(FGroundProgram, 'eye', FCamera.Eye);
  glUniform4f(glGetUniformLocation(FGroundProgram, 'corners'), Low.X, Low.Y, High.X, High.Y);
  { Long shadows go farther than everything else, where the picture would end. }
  glEnable(GL_DEPTH_CLAMP);
  PushBack(1.5);
  if FCamera.Eye.Z < 0 then glDepthMask(0);
  glUniform1f(glGetUniformLocation(FGroundProgram, 'hides'), Ord(Hides));
  glUniform1f(glGetUniformLocation(FGroundProgram, 'plain'), Ord(Ground <> clNone));
  if Ground <> clNone then SendColor(FGroundProgram, 'ground', Ground);
  glBindVertexArray(FSkyArray);
  glDrawArrays(GL_TRIANGLES, 0, 6);
  glDepthMask(1);
  glDisable(GL_POLYGON_OFFSET_FILL);
  KeepDepth;
end;

procedure TScenePainter.DrawLines(Lines: TSceneLines; OnTop: Boolean);
begin
  if OnTop then
    glDisable(GL_DEPTH_TEST);
  DrawLines(Lines, NoPlace3);
  glEnable(GL_DEPTH_TEST);
end;

{ What lines and profiles have in common }
procedure TScenePainter.DrawStrips(Item: TSceneItem; const Place: TPlace3; Fade: Single;
  const Ends: TSceneEnds);
const
  { How much wider the thick part is }
  MoreWidth = 2;
var
  Columns: array[0..8] of Single;

  procedure Put(Column: Integer; const V: TVector3);
  begin
    Columns[Column * 3] := V.X;
    Columns[Column * 3 + 1] := V.Y;
    Columns[Column * 3 + 2] := V.Z;
  end;

begin
  if (Item.Count = 0) or FCasting or FWalking then Exit;
  glUseProgram(FLineProgram);
  SendPlace(FLineSpots, Item, Place);
  SendCuts(FLineSpots, FCamera.Eye);
  glUniform4f(FLineSpots.View, FCamera.Forward.X, FCamera.Forward.Y, FCamera.Forward.Z,
    Ord(FCamera.Projection = pkParallel));
  glUniform2f(FLineSpots.Size, FWidth, FHeight);
  glUniform1f(FLineSpots.Scale, FPixelScale);
  glUniform2f(FLineSpots.Fade, EnsureRange(Fade, 0, 1), 0);
  glUniform4f(FLineSpots.Ends, Ends.Extension, 0, 0, 0);
  glUniform1f(FLineSpots.ByAxis, Ord(Ends.ByAxis));
  if Ends.ByAxis then
  begin
    Put(0, FEdgeAxes.X);
    Put(1, FEdgeAxes.Y);
    Put(2, FEdgeAxes.Z);
    glUniformMatrix3fv(FLineSpots.Axes, 1, 0, @Columns[0]);
  end;
  glUniform1f(FLineSpots.Dotted, Ord(Ends.Dotted) * Ord(lpDotted));
  glUniform1f(FLineSpots.Starts, Ord(CutsFront));
  glUniform1f(FLineSpots.Behind, Ends.Behind);
  if Ends.Strokes = nil then
    glUniform3f(FLineSpots.Close, Ends.First, 1 / Max(Ends.Last - Ends.First, 1e-3),
      Ends.NearWidth)
  else
    glUniform3f(FLineSpots.Close, 0, 0, 0);
  if PrepareStrokes(Ends.Strokes) then
  begin
    { What is light in them does not hide what comes later. }
    glDepthMask(0);
    DrawItem(Item);
    glDepthMask(1);
    glBindTexture(GL_TEXTURE_2D, 0);
    Exit;
  end;
  DrawItem(Item);
  if Ends.Bold <= 1 then Exit;
  glUniform4f(FLineSpots.Ends, Ends.Extension, Ends.Bold, MoreWidth, 0);
  DrawItem(Item);
  glUniform4f(FLineSpots.Ends, Ends.Extension, Ends.Bold, MoreWidth, 1);
  DrawItem(Item);
end;

procedure TScenePainter.DrawLines(Lines: TSceneLines; const Place: TPlace3; Fade: Single);
begin
  DrawStrips(Lines, Place, Fade, NoEnds);
end;

procedure TScenePainter.DrawLines(Lines: TSceneLines; const Place: TPlace3; Fade: Single;
  const Ends: TSceneEnds);
begin
  DrawStrips(Lines, Place, Fade, Ends);
end;

procedure TScenePainter.DrawCurves(Curves: TSceneCurves; const Place: TPlace3; Fade: Single;
  const Ends: TSceneEnds);
begin
  DrawStrips(Curves, Place, Fade, Ends);
end;

procedure TScenePainter.DrawProfiles(Profiles: TSceneProfiles);
begin
  DrawStrips(Profiles, NoPlace3, 0, NoEnds);
end;

procedure TScenePainter.DrawProfiles(Profiles: TSceneProfiles; const Place: TPlace3;
  Fade: Single);
begin
  DrawStrips(Profiles, Place, Fade, NoEnds);
end;

procedure TScenePainter.DrawProfiles(Profiles: TSceneProfiles; const Place: TPlace3;
  Fade: Single; const Ends: TSceneEnds);
begin
  DrawStrips(Profiles, Place, Fade, Ends);
end;

procedure TScenePainter.DrawPicture(Picture: TScenePicture; Opacity: Single);
begin
  if (Picture.Count = 0) or (Picture.PixelWidth = 0) or FCasting or FWalking then Exit;
  if (Picture.FPainter <> nil) and (Picture.FPainter <> Self) then
    raise ESceneError.Create('Another view draws this already.');
  glUseProgram(FPictureProgram);
  SendMatrix(FPictureProgram, Picture);
  glActiveTexture(GL_TEXTURE0);
  Picture.SendTexture;
  glUniform1i(glGetUniformLocation(FPictureProgram, 'image'), 0);
  glUniform1f(glGetUniformLocation(FPictureProgram, 'opacity'), EnsureRange(Opacity, 0, 1));
  PushBack(2);
  DrawItem(Picture);
  glDisable(GL_POLYGON_OFFSET_FILL);
  glBindTexture(GL_TEXTURE_2D, 0);
end;

procedure TScenePainter.DrawText(Text: TSceneText; OnTop: Boolean);
begin
  if (Text.Count = 0) or FCasting or FWalking then Exit;
  if (Text.FPainter <> nil) and (Text.FPainter <> Self) then
    raise ESceneError.Create('Another view draws this already.');
  glUseProgram(FTextProgram);
  SendMatrix(FTextProgram, Text);
  glActiveTexture(GL_TEXTURE0);
  Text.SendTexture;
  glUniform1i(glGetUniformLocation(FTextProgram, 'sheet'), 0);
  PushBack(2);
  { The clear parts of a letter reach into the next one, which they shall not hide. }
  glDepthMask(0);
  if OnTop then glDisable(GL_DEPTH_TEST);
  DrawItem(Text);
  if OnTop then glEnable(GL_DEPTH_TEST);
  glDepthMask(1);
  glDisable(GL_POLYGON_OFFSET_FILL);
  glBindTexture(GL_TEXTURE_2D, 0);
end;

function TScenePainter.BeginCanvas(Width, Height: Integer): Boolean;
var
  Samples, Most, I: Integer;

  procedure Attach(Buffer, Kind, Place: Cardinal; Samples: Integer);
  begin
    glBindRenderbuffer(GL_RENDERBUFFER, Buffer);
    glRenderbufferStorageMultisample(GL_RENDERBUFFER, Samples, Kind, Width, Height);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, Place, GL_RENDERBUFFER, Buffer);
  end;

begin
  Result := False;
  if (Width < 1) or (Height < 1) or (Max(Width, Height) > MaxPictureSide) then Exit;
  FCanvasTarget := 0;
  glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, @FCanvasTarget);
  Most := 0;
  glGetIntegerv(GL_MAX_SAMPLES, @Most);
  FWidth := Width;
  FHeight := Height;
  glGenFramebuffers(2, @FCanvas[0]);
  glGenRenderbuffers(2, @FCanvasBuffers[0]);
  glGenRenderbuffers(1, @FCanvasDepth);
  Samples := Min(Most, 4);
  { Without room for several colors one is enough. }
  for I := 1 to 2 do
  begin
    glBindFramebuffer(GL_FRAMEBUFFER, FCanvas[1]);
    Attach(FCanvasBuffers[1], GL_RGBA8, GL_COLOR_ATTACHMENT0, 0);
    Result := glCheckFramebufferStatus(GL_FRAMEBUFFER) = GL_FRAMEBUFFER_COMPLETE;
    glBindFramebuffer(GL_FRAMEBUFFER, FCanvas[0]);
    Attach(FCanvasBuffers[0], GL_RGBA8, GL_COLOR_ATTACHMENT0, Samples);
    Attach(FCanvasDepth, GL_DEPTH_COMPONENT24, GL_DEPTH_ATTACHMENT, Samples);
    Result := Result and
      (glCheckFramebufferStatus(GL_FRAMEBUFFER) = GL_FRAMEBUFFER_COMPLETE);
    if Result then Break;
    Samples := 0;
  end;
  { The shadows of something else }
  ForgetMaps;
  if not Result then EndCanvas(nil);
end;

procedure TScenePainter.EndCanvas(Bitmap: TBitmap);
begin
  if Bitmap <> nil then
  begin
    glBindFramebuffer(GL_READ_FRAMEBUFFER, FCanvas[0]);
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, FCanvas[1]);
    glBlitFramebuffer(0, 0, FWidth, FHeight, 0, 0, FWidth, FHeight, GL_COLOR_BUFFER_BIT,
      GL_NEAREST);
    glBindFramebuffer(GL_FRAMEBUFFER, FCanvas[1]);
    CopyTo(Bitmap);
  end;
  glBindFramebuffer(GL_FRAMEBUFFER, FCanvasTarget);
  glBindRenderbuffer(GL_RENDERBUFFER, 0);
  glDeleteFramebuffers(2, @FCanvas[0]);
  glDeleteRenderbuffers(2, @FCanvasBuffers[0]);
  glDeleteRenderbuffers(1, @FCanvasDepth);
  ForgetMaps;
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
