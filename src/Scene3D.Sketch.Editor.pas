{ The drawing tools: what clicks, moves and typed measurements do to the model, and how the
  model and the preview are drawn. }
unit Scene3D.Sketch.Editor;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, StrUtils, Classes, Math, System.UITypes, Vcl.Graphics, Vcl.Controls,
  Scene3D.Geometry, Scene3D.Painter, Scene3D.View, Scene3D.Sketch.Model, Scene3D.Sketch.Drawing,
  Scene3D.Sketch.Grip, Scene3D.Sketch.Images, Scene3D.Sketch.Look, Scene3D.Sketch.Notes,
  Scene3D.Sketch.Path, Scene3D.Sketch.Show, Scene3D.Sketch.Snap, Scene3D.Sketch.Solid,
  Scene3D.Sketch.Text, Scene3D.Sketch.Units, Scene3D.Sketch.NoteShow, Scene3D.Sketch.Section,
  Scene3D.Sketch.Cut,
  Scene3D.Sketch.SectionShow, Scene3D.Sketch.Terrain, Scene3D.Sketch.Ground, Scene3D.Sketch.Meet,
  Scene3D.Sketch.Texture, Scene3D.Sketch.Letters, Scene3D.Sketch.Along,
  Scene3D.Sketch.Person;

type
  TSketchTool = (stNone, stSelect, stErase, stPaint, stLine, stArc, stRectangle, stCircle, stPolygon,
    stPushPull, stMove, stRotate, stScale, stOffset, stCalibrate, stTape, stProtractor, stSize,
    stLabel, stFollow, stShell, stIntersect, stUnion, stSubtract, stTrim, stSplit,
    stSection, stPlace, stGrid, stLift, stStamp, stDrape, stDetail, stFlip, stTexture,
    { More to draw with. stRotated is a rectangle that is turned, and stFreehand follows the
      mouse. }
    stCenterArc, stPie, stPointArc, stRotated, stFreehand,
    { Turns what is selected over to the other side of a plane }
    stMirror,
    { Selects what the mouse goes around }
    stLasso,
    { Puts the axes somewhere else, with a point and two directions }
    stAxes,
    { Gives a tag to what the mouse clicks }
    stTag,
    { Repeats groups and components along edges }
    stAlong);

  { How far the user has come with a tool }
  TToolStep = record
    Clicks: Integer;
    Points: array[0..2] of TVector3;
    { The plane that is drawn in }
    Normal: TVector3;
    { For stCalibrate, the number of a drawing }
    Face: Integer;
    { Where the mouse is in space, and the lengths, angle or factor that follow from it }
    Current: TVector3;
    Sizes: array[0..1] of Double;
    { Makes a copy. For stFollow, goes around a face instead of along edges. }
    Copies: Boolean;
    { For stTape, the direction of the edge that a guide goes along. Zero when it began at a
      point. For stArc, the plane that it began in. }
    Along: TVector3;
    { For stSize and stLabel }
    Size: TSketchSize;
    { For stMove, the number of a single corner that moves, counted from 1. 0 without one. }
    Corner: Integer;
    { For stMove, the circle or the arcs that change with the point that the mouse holds }
    Grips: TCurveGrips;
    { For stMove, where it can go without folding faces, as WaysOf tells it }
    Ways: Integer;
    Way: TVector3;
    { For stMove, the points of the model that go, and where the face looks that the mouse
      holds. Zero without one. }
    Going: TArray<Boolean>;
    Side: TVector3;
    { For stPushPull, the face can only come out. }
    OnlyOut: Boolean;
    { For stFreehand. For stLine, the corners before the last one }
    Trail: TVectors;
    { The step has selected what it works on, and it is not selected any more after it. }
    Alone: Boolean;
    { For stAlong, the places that are repeated }
    Taken: TIndexes;
    { For stAxes, how many axes further than usual the one is that the mouse sets: the first and
      the second one }
    Turns: array[0..1] of Integer;
    { For stOffset without a face, the edges that were selected }
    Line: TSketchPath;
  end;

  { What stPlace puts into the model with the next click }
  TLooseContent = record
    { For those of PlaceLetters }
    Letters: string;
    Name: string;
    IsGroup: Boolean;
    Content: TSketchContent;
    Show: TContentShow;
    { It was copied. It keeps its direction, and its materials and parts are in the model
      already, in a change that ends with it. }
    IsClip: Boolean;
    Clip: TSketchClip;
  end;

  { The face whose picture stTexture changes }
  THeldTexture = record
    { -1 without one }
    Face: Integer;
    Back: Boolean;
    { Of the side that is seen }
    Normal: TVector3;
    Outline: TVectors;
    { Where the face was clicked }
    Spot: TVector3;
    Map: TTextureMap;
    Pins: TTexturePins;
    { What it was before the mouse moves it }
    OldMap: TTextureMap;
    OldPins: TTexturePins;
    { What the mouse holds: the number of a pin, or -1 for the picture itself. Without a
      click, what it would hold. }
    Pin: Integer;
  end;

  TTextureChange = (tcTurn, tcFlipAcross, tcFlipUp, tcReset);

  { Asks the user something. False is no. }
  TAskEvent = function(const Text: string): Boolean of object;
  { Lets the user write a text, which can have several lines. False leaves it. }
  TWriteEvent = function(var Text: string): Boolean of object;

  { A drawing on the graphics card, and what it was made from }
  TShownDrawing = record
    Source: TSketchDrawing;
    Texts: TSceneText;
    Picture: TScenePicture;
    Lines: TSceneLines;
    Used: Boolean;
  end;

  { What can have a tag }
  TTaggedKind = (mkNone, mkEdge, mkFace, mkPlace, mkGuide, mkSize, mkSection);

  TSketchEditor = class
  private
    FShown: array of TShownDrawing;
    FXRay: Boolean;
    FHidesModel: Boolean;
    FBrush: TSketchMaterial;
    FClip: TSketchClip;
    { For stLasso }
    FLasso: TArray<TPicturePoint>;
    { How many parts an arc has }
    FArcSides: Integer;
    FSheets: TSceneMesh;
    { Where the material was taken from, when its picture was placed there }
    FSample: TTextureSample;
    { Of dimensions that are made from now on }
    FSizeEnds: TSizeEnds;
    FSizeAlong: Boolean;
    FModel: TSketchModel;
    FView: TSceneView;
    { What is drawn in place of the model while TakePicture works, or nil }
    FQuiet: TModelShow;
    FQuietModel: TSketchModel;
    FQuietNotes: TShownNotes;
    FQuietBuilt: Integer;
    FPictureAxes: Boolean;
    FTool: TSketchTool;
    FStep: TToolStep;
    { The last finished step, which typed numbers can still correct }
    FLast: TToolStep;
    FCanCorrect: Boolean;
    FSnap: TSnap;
    FHover: Integer;
    { What the tool stTag gives, and what is under the mouse: a tag, or -1 when nothing is }
    FTag, FTagUnder: Integer;
    FLimit: Double;
    FLastPush: Double;
    FSides, FCorners: Integer;
    FTyped: string;
    FError: string;
    { An axis that the user chose with an arrow key, from 1 to 3 }
    FLock: Integer;
    FShiftWay: TVector3;
    FShiftLocked: Boolean;
    FX, FY, FDownX, FDownY: Integer;
    FPressed, FStarted, FBox: Boolean;
    FClickTime: QWord;
    FClickCount: Integer;
    FShift: TShiftState;
    FShow: TModelShow;
    FNotes: TNoteShow;
    FSections: TSectionShow;
    FLoose: TLooseContent;
    { For the tools that change the ground: the fields of a new grid, how far stLift reaches,
      and how wide the slopes around a level place are }
    FGridStep, FReach, FMargin: Double;
    { The ground that is changed, or for stFlip the one below the mouse }
    FSpot: TGroundSpot;
    { Whether there is ground below the mouse }
    FHasSpot: Boolean;
    { Where a body stands that the ground is made level for, and how high }
    FPads: TOutlines;
    FPadLevel: Double;
    { The edge that stFlip would turn }
    FHasTurn: Boolean;
    FTurnA, FTurnB: TVector3;
    FHeld: THeldTexture;
    { What FNotes shows, from the last call of Build }
    FShownNotes: TShownNotes;
    { Whether stTape and stProtractor leave a guide }
    FMakesGuides: Boolean;
    { What stTape has measured without leaving a guide, or 0 }
    FMeasured: Double;
    { What stSize measures, when it is a circle }
    FRound: TSketchRound;
    { For stFollow: the edges up to the mouse, and the path that the face takes. For stAlong
      it is that of the copies. }
    FWay: TEdgeWay;
    FPath: TSketchPath;
    { Whether the face cannot take this path }
    FBlocked: Boolean;
    FAlong: TAlongStyle;
    { For the solid tools: the part below the mouse, or -1, and whether that is a solid. The
      version of its content tells whether that has to be found out again. }
    FUnder, FUnderVersion: Integer;
    FUnderSolid: Boolean;
    { The revision after SoftenSelected, or -1 }
    FSoftened: Integer;
    FOnAsk: TAskEvent;
    FOnWrite: TWriteEvent;
    FFrames, FGuide, FTop: TSceneLines;
    FBuilt, FBuiltHover: Integer;
    FDirty: Boolean;
    FOnChange: TNotifyEvent;
    procedure DressSizes(IsEnds: Boolean; Ends: TSizeEnds; Along: Boolean);
    procedure Apply;
    procedure ApplyTyped(const Values: TTypedValues);
    procedure Build;
    procedure BuildDrawings;
    procedure Changed;
    function Changes: Boolean;
    function CornerHere(Edge: Integer): Integer;
    { Selects all edges at a corner }
    procedure SelectAround(Corner: Integer);
    procedure Click;
    procedure Correct(const Values: TTypedValues);
    procedure EraseAt(X, Y: Integer);
    procedure Finish;
    procedure PaintAt(X, Y: Integer; Shift: TShiftState);
    function TaggedAt(X, Y: Integer; out Index: Integer): TTaggedKind;
    function TagOf(Kind: TTaggedKind; Index: Integer): Integer;
    procedure TagAt(X, Y: Integer; Shift: TShiftState);
    procedure TrackTag;
    function GetTag: Integer;
    procedure SetTag(Value: Integer);
    function TexturedFaces: TIndexes;
    { The only thing that is selected, when that is a solid, or -1 }
    function FirstSolid: Integer;
    { Combines all that is selected, when that is more than one and the order does not matter }
    procedure CombineSelected;
    function Combine(First, Second: Integer): Boolean;
    procedure SolidAt(X, Y: Integer);
    procedure TrackSolid;
    function GetSolidHint: string;
    { The section plane that a click would make now }
    function NewSectionHere: TSketchSection;
    procedure PlaceSection;
    function FindSection(X, Y: Integer): Integer;
    function GetSelectedSection: Integer;
    { Where a click would put FLoose now }
    function PlaceForLoose: TPlace3;
    procedure DropLoose;
    procedure PutLoose;
    function TakeIn(var Clip: TSketchClip): Boolean;
    { The only place that is selected, when its letters can be made again }
    function FindLetters(out Place: Integer; out Style: TLetterStyle): Boolean;
    { Whether a click was for the ground, and all is done }
    function OnlySelectedFace: Integer;
    function HasMarkedGround: Boolean;
    function ClickGround: Boolean;
    procedure TrackGround;
    procedure ChangeGround;
    function FindPads: Boolean;
    { Selects what is below the mouse, to be used on the ground }
    function PickBody: Boolean;
    procedure GuideGround(Painter: TScenePainter);
    procedure DropTexture;
    { False when the face has no picture that can be moved }
    function HoldTexture(Face: Integer; const Spot: TVector3): Boolean;
    { Follows what has happened to the face in another way, such as Undo }
    procedure FreshTexture;
    { The side of a face that the user sees }
    function SeesBack(Face: Integer): Boolean;
    function PinHere: Integer;
    { False when the picture cannot lie like this }
    function MoveTexture(const Pins: TTexturePins): Boolean;
    procedure TrackTexture;
    procedure ClickTexture;
    procedure TypeTexture(const Values: TTypedValues);
    function GetTextureHint: string;
    function GetTextureMeasure: string;
    procedure SetBrush(const Value: TSketchMaterial);
    procedure FollowScale(const Center: TVector3; Factor: Double);
    function GetMeasure: string;
    function GetMeasureName: string;
    { Whether the navigation of the view has a value that can be typed }
    function HasCameraValue: Boolean;
    function TypeCamera(Text: string): Boolean;
    function GetHint: string;
    function GridAngle(Angle: Double): Double;
    procedure FindGrip;
    function IsBody(Face: Integer): Boolean;
    function IsEdge(const A, B: TVector3): Boolean;
    function IsRoundHere: Boolean;
    function LeavesGuide: Boolean;
    function NewGuideHere: TSketchGuide;
    function FindNote(X, Y: Integer; OnlyTexts: Boolean; out Guide, Size: Integer): Boolean;
    procedure ResizeModel(const Values: TTypedValues);
    procedure TrackTape;
    procedure TrackSize;
    procedure TrackLabel;
    { What a label says before the user writes something: a length, an area, a name or a
      place }
    function TextHere: string;
    { False when the user wants no text }
    function WriteText(var Text: string): Boolean;
    procedure WriteLabel(Index: Integer);
    procedure TrackFollow;
    { For stAlong: takes what is selected, and the path when that is selected, too }
    procedure BeginAlong;
    function FindAlong(out Place: Integer; out Style: TAlongStyle): Boolean;
    function LockWay: TVector3;
    function GetAxisWay(Axis: Integer): TVector3;
    { The axis that stAxes sets with a click, from 1 to 3. Usually it is red, and then green. }
    function AxisOf(Click: Integer): Integer;
    { The axes that stAxes would make now }
    function AxesHere: TPlace3;
    procedure ClickAxes;
    { The directions of the axes, from 1 to 3 }
    property AxisWays[Axis: Integer]: TVector3 read GetAxisWay;
    function OnPlane(const Origin, Normal: TVector3): TVector3;
    procedure HoldWay;
    function PlaneHere: TVector3;
    function PlaneTo(const Before: TVector3): TVector3;
    procedure SelectAt(X, Y: Integer; Shift: TShiftState);
    procedure SelectNote(Guide, Size: Integer; Value: Boolean);
    function OnlyWhole: Boolean;
    procedure SelectBox;
    { The planes that a selection can be turned over at }
    function MirrorPlane(Axis: Integer): TVectors;
    procedure FindMirror;
    procedure AddToLasso;
    procedure TrackArc;
    procedure TrackRotated;
    procedure TrackTrail;
    function CenterArcPath: TVectors;
    function PointArcPath: TVectors;
    function RotatedPath: TVectors;
    procedure SetTool(Value: TSketchTool);
    procedure Track;
    procedure BuildGuide(Painter: TScenePainter);
    function CirclePath(Sides: Integer): TVectors;
    function ArcPath: TVectors;
    function RectanglePath: TVectors;
    procedure Pick(Sender: TObject; const Ray: TRay3; var Point: TVector3; var Found: Boolean);
  public
    constructor Create(View: TSceneView);
    destructor Destroy; override;
    { Takes over what has changed in the model. Draw does it, too. }
    procedure Prepare;
    { The pictures behind the model }
    procedure DrawBehind(Painter: TScenePainter);
    procedure Draw(Painter: TScenePainter);
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure MouseMove(Shift: TShiftState; X, Y: Integer);
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    { True when the key was for the tool }
    function KeyDown(Key: Word; Shift: TShiftState): Boolean;
    function KeyPress(Key: Char): Boolean;
    { Takes back what is not finished yet }
    procedure Cancel;
    procedure Undo;
    procedure Redo;
    procedure EraseSelected;
    procedure ReverseSelected;
    procedure InvertSelection;
    { What was copied stays when another model is loaded. }
    procedure Copy;
    procedure Cut;
    { Lets it hang at the mouse, or puts it where it was }
    procedure Paste(InPlace: Boolean = False);
    { Whether something was copied }
    function CanPaste: Boolean;
    function HasLocked: Boolean;
    procedure LockSelected(Value: Boolean);
    { Draws edges where the selected faces go through others }
    procedure MeetSelected(Rule: TMeetRule);
    { Removes what is not used anywhere }
    procedure Purge(out NumParts, NumMaterials, NumTags: Integer);
    { Changes how a picture lies on the face that the tool stTexture has, or else on the
      selected faces. It turns against the clock by Angle in degrees. False when there is no
      picture, and then Hint tells it. }
    function ChangeTexture(Change: TTextureChange; Angle: Double = 90): Boolean;
    { Whether the pictures there are projected, which is for taking them to other faces }
    function TextureProjected: Boolean;
    function ProjectTexture(Value: Boolean): Boolean;
    { Makes a group or a component of what is selected }
    procedure MakePart(IsGroup: Boolean; const Name: string);
    { Whether there is something that a part can be made of }
    function CanMakePart: Boolean;
    function HasPlaceSelected: Boolean;
    { Takes the selected parts apart }
    procedure Explode;
    { Lets the selected components change without the others }
    procedure MakeUnique;
    { Makes the selected edges soft where the faces beside them make a small enough angle, and
      the others sharp. Called again while nothing else happens, it is the same step, so that a
      slider can follow the mouse. }
    procedure SoftenSelected(const Softening: TSoftening);
    { Selects groups and components by their paths, see TSketchModel.OpenPath. What they are in
      is opened, and only those that are in the same one as the first can be selected with it.
      Of what is in something locked the locked one is selected. }
    procedure SelectPlaces(const Paths: array of TIndexes);
    { The same as in the model. Hint tells why something did not go into another one. }
    function NameAt(const Path: TIndexes; const Name: string): Boolean;
    function HideAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
    function LockAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
    function MoveInto(const Paths: array of TIndexes; const Target: TIndexes;
      out Moved: TIndexLists): Boolean;
    { Lets something that was copied hang at the mouse until a click puts it somewhere, without
      changing what Paste puts in. False when it would be in itself, which Hint tells. }
    function PlaceClip(var Clip: TSketchClip): Boolean;
    procedure SelectPlacesOf(Part: Integer);
    function ReplaceSelected(Part: Integer): Integer;
    procedure NamePart(Part: Integer; const Name: string);
    procedure HideSelected;
    procedure ShowSelected;
    procedure ShowAll;
    procedure EraseGuides;
    { Lets this section plane cut, or none when it does already or with -1 }
    procedure ToggleSection(Index: Integer);
    procedure NameSection(Index: Integer; const Name, Symbol: string);
    { Looks straight at what a section plane has cut }
    procedure LookAtSection(Index: Integer);
    { Makes a group of what a section plane goes through. False when there is nothing. }
    function GroupSection(Index: Integer): Boolean;
    { The only section plane that is selected, or -1 }
    property SelectedSection: Integer read GetSelectedSection;
    { Letters that follow the mouse until a click puts them somewhere. Raises ESketchError as
      LetterContent. }
    procedure PlaceLetters(const Style: TLetterStyle);
    { What the letters are made of that are selected, and other ones instead of them at the
      same place. False without any, and after something in them was changed by hand. }
    function SelectedLetters(out Style: TLetterStyle): Boolean;
    function ChangeLetters(const Style: TLetterStyle): Boolean;
    { How the copies are spread that are selected, and another way for them. False without any,
      after somebody has changed them by hand, and when it does not work. }
    function SelectedAlong(out Style: TAlongStyle): Boolean;
    function ChangeAlong(const Style: TAlongStyle): Boolean;
    { What was repeated and the path instead of the copies that are selected }
    function UndoAlong: Boolean;
    { Lets the user choose a place for something new with a click. It lies on the face there
      with its lower side, and its X axis stays level. The tool is stPlace until then, and
      stSelect afterwards. Another tool or Esc gives it up. }
    procedure PlaceContent(IsGroup: Boolean; const Name: string;
      const Content: TSketchContent);
    { Makes ground between the contour lines that are selected. False when there are too few,
      and then Hint tells why. }
    function MakeTerrain: Boolean;
    { Changes the model with something that it can do by itself, as one step for Undo }
    procedure BeginStep;
    procedure EndStep;
    { Goes out of the part that is open }
    procedure ClosePart;
    { Adds a drawing to be traced }
    procedure AddDrawing(const Drawing: TSketchDrawing);
    { Hides the selected drawings or all of them, or shows all }
    procedure ShowDrawings(Value: Boolean);
    { For a model that was loaded or cleared }
    procedure Restart;
    { Letters belong to a measurement now }
    function IsTyping: Boolean;
    property Model: TSketchModel read FModel;
    { Another model as a component, which is selected then. See Scene3D.Sketch.Import. }
    procedure AddModel(const Name: string; const Source: TSketchState);
    { The view as a picture of another size, without what is selected and what the tool shows.
      Lines are LineScale times as thick. False when it could not be drawn. }
    function TakePicture(Bitmap: TBitmap; Width, Height: Integer;
      LineScale: Double = 1): Boolean;
    { Another model alone on white, seen from the front right and above. False when it could not
      be drawn. }
    function TakeSample(Source: TSketchModel; Bitmap: TBitmap; Width, Height: Integer): Boolean;
    { For several pictures: between these TakePicture shows PictureModel, a copy that the
      program can change, for example with ShowScene. }
    procedure BeginPictures;
    procedure EndPictures;
    property PictureModel: TSketchModel read FQuietModel;
    { What draws it, or Show when there is none }
    function PictureShow: TModelShow;
    { Until EndPictures. The axes only help with drawing, so usually they are left out. }
    property PictureAxes: Boolean read FPictureAxes write FPictureAxes;
    property Show: TModelShow read FShow;
    property Tool: TSketchTool read FTool write SetTool;
    { What the tool stPaint paints with. Without a name it takes the material away. The model
      gets it when it is used for the first time. }
    property Brush: TSketchMaterial read FBrush write SetBrush;
    { How the tool stAlong spreads the copies. Set it before the tool. }
    property AlongStyle: TAlongStyle read FAlong write FAlong;
    { What the tool stTag gives, or 0 to take the tag away }
    property Tag: Integer read GetTag write SetTag;
    { What the lines of the selected dimensions and labels end with, and whether the texts of
      dimensions lie along their lines. New dimensions look like that, too. }
    procedure EndSizes(Ends: TSizeEnds);
    procedure LaySizes(Along: Boolean);
    property SizeEnds: TSizeEnds read FSizeEnds;
    property SizeAlong: Boolean read FSizeAlong;
    { How the model is shown }
    procedure SetStyle(const Value: TSketchStyle);
    procedure SetShadows(const Value: TSketchShadows);
    { How lengths are told and typed from now on }
    procedure SetUnits(const Value: TSketchUnits);
    { The title and the description of the model }
    procedure SetAbout(const Value: TSketchAbout);
    { Where the axes are. While a part is open these do nothing. }
    procedure PlaceAxes(const Place: TPlace3);
    procedure ResetAxes;
    { Along the axes as they are now, and then around the blue, the green and the red one of
      them by so many degrees. That is the same as around red, and then around the green and
      the blue one where they have come to. }
    procedure MoveAxes(const Way, Turn: TVector3);
    { Lays the red and the green axis into the first face that is selected }
    function AlignAxes: Boolean;
    { After the model has changed its style by itself }
    procedure FollowStyle;
    { Goes through the faces to what is behind them }
    property XRay: Boolean read FXRay;
    { Leaves only what is behind the model and before it. Pictures are taken with the model. }
    property HidesModel: Boolean read FHidesModel write FHidesModel;
    property MakesGuides: Boolean read FMakesGuides write FMakesGuides;
    property Snap: TSnap read FSnap;
    property Hint: string read GetHint;
    property MeasureName: string read GetMeasureName;
    property Measure: string read GetMeasure;
    { Before the whole model gets another size. Without it nobody is asked. }
    property OnAsk: TAskEvent read FOnAsk write FOnAsk;
    { For a new label, or one that was clicked twice. Without it a label says what it points
      at. }
    property OnWrite: TWriteEvent read FOnWrite write FOnWrite;
    { After everything that changes the model, the hint or the measurement }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ The sky, the axes and how large everything is, as the model says it }
procedure SetUpView(View: TSceneView; Model: TSketchModel; Figure: TPersonFigure);

implementation

const
  PlanColor = TColor($00A07850);
  { Of what is drawn just now }
  InkColor = TColor($00242120);
  { Of what a face follows }
  PathColor = TColor($002828C8);
  { What most plans use. The system finds letters that it lacks in another font. }
  PlanFont = 'Arial';
  AxisColors: array[1..3] of TColor = ($002828C8, $0028A028, $00C83C28);
  { Of the picture that a lens of so many millimeters belongs to }
  FilmSize = 36;
  { What counts as a drag, in pixels }
  DragReach = 6;
  DoubleClickTime = 450;
  FixedPoints = [skOrigin, skEnd, skMiddle, skCenter, skEdge, skCross, skGuide, skGuidePoint];
  { These change the model while the mouse moves. }
  { They work with what is there, and need no places in space. }
  SolidTools = [stShell..stSplit];
  { With typed numbers they get another size before the first click. }
  GroundTools = [stGrid, stLift, stStamp];
  StillTools = [stNone..stPaint, stLasso, stTag] + SolidTools;
  { Their second point gives a direction in the plane, which likes to be that of an axis. }
  TurnTools = [stCircle, stPolygon, stRotate, stProtractor, stCenterArc, stPie];
  ArcTools = [stArc, stCenterArc, stPie, stPointArc];
  { How far the planes of stMirror go beyond the selection, as a part of its size }
  MirrorMargin = 0.175;
  { How close to a corner or an edge of the ground stDetail takes it, in pixels }
  GroundReach = 5;
  { How far the mouse goes before a line that follows it gets another point, in pixels }
  TrailStep = 5;
  LiveTools = [stPushPull, stMove, stRotate, stScale, stOffset, stFollow, stLift, stStamp,
    stDetail, stAlong];
  AlongName = '경로를 따라 복사';
  InItself = '컴포넌트를 자기 자신 안에 넣을 수 없습니다.';

{ In the middle of the corners, which can be outside of a face that is bent }
function FaceMiddle(Model: TSketchModel; Face: Integer): TVector3;
var
  Loop: TVectors;
  I: Integer;
begin
  Loop := Model.FaceVectors(Face);
  Result := Vector3(0, 0, 0);
  for I := 0 to High(Loop) do
    Result := Add3(Result, Scale3(Loop[I], 1 / Length(Loop)));
end;

function SameLoop(const A, B: TVectors): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  for I := 0 to High(A) do
    if Result and (Length3(Sub3(A[I], B[I])) > SamePoint) then Exit(False);
end;

constructor TSketchEditor.Create(View: TSceneView);
begin
  inherited Create;
  FView := View;
  FView.OnPick := Pick;
  FModel := TSketchModel.Create;
  FShow := TModelShow.Create(FModel);
  FNotes := TNoteShow.Create;
  FSections := TSectionShow.Create;
  FMakesGuides := True;
  FFrames := TSceneLines.Create;
  FGuide := TSceneLines.Create;
  FTop := TSceneLines.Create;
  FHover := -1;
  FBuilt := -1;
  FSoftened := -1;
  FSides := 24;
  FCorners := 6;
  FGridStep := 1000;
  FReach := 3000;
  FMargin := 1000;
  FTool := stSelect;
  FArcSides := 12;
  FAlong := DefaultAlong;
  FSheets := TSceneMesh.Create;
  DropTexture;
end;

destructor TSketchEditor.Destroy;
var
  I: Integer;
begin
  FView.OnPick := nil;
  EndPictures;
  for I := 0 to High(FShown) do
  begin
    FShown[I].Picture.Free;
    FShown[I].Lines.Free;
    FShown[I].Texts.Free;
  end;
  FShow.Free;
  FNotes.Free;
  FSections.Free;
  FLoose.Show.Free;
  FFrames.Free;
  FGuide.Free;
  FSheets.Free;
  FTop.Free;
  FModel.Free;
  inherited Destroy;
end;

procedure TSketchEditor.Changed;
begin
  FreshTexture;
  FView.Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSketchEditor.Pick(Sender: TObject; const Ray: TRay3; var Point: TVector3;
  var Found: Boolean);
var
  Way, PlanWay: Double;
begin
  Found := FModel.Meets(Ray, Way);
  if (FModel.DrawingAt(Ray, PlanWay) >= 0) and (not Found or (PlanWay < Way)) then
  begin
    Found := True;
    Way := PlanWay;
  end;
  if Found then
    Point := PointOnRay(Ray, Way);
end;

{ Steps }

procedure TSketchEditor.Cancel;
begin
  if FModel.Changing then
    FModel.CancelChange;
  if (FTool = stTexture) and (FStep.Clicks > 0) then
  begin
    FHeld.Map := FHeld.OldMap;
    FHeld.Pins := FHeld.OldPins;
  end;
  if FStep.Alone then
    FModel.SelectNone;
  FStep := Default(TToolStep);
  FStep.Face := -1;
  FWay := Default(TEdgeWay);
  FPath := Default(TSketchPath);
  FBlocked := False;
  if FTool = stPlace then DropLoose;
  FPads := nil;
  FHasTurn := False;
  FHasSpot := False;
  FTyped := '';
  FError := '';
  FLock := 0;
  FShiftLocked := False;
  FBox := False;
  FPressed := False;
  FStarted := False;
  FHover := -1;
  FUnder := -1;
  FCanCorrect := False;
  FMeasured := 0;
  FDirty := True;
  Changed;
end;

procedure TSketchEditor.Restart;
begin
  Cancel;
  DropTexture;
  FSnap.Kind := skNone;
end;

procedure TSketchEditor.SetTool(Value: TSketchTool);
var
  I, Face, Count: Integer;
begin
  Cancel;
  DropTexture;
  FTool := Value;
  FSnap.Kind := skNone;
  FUnder := -1;
  FTagUnder := -1;
  if FTool in [stShell, stIntersect, stUnion] then
    CombineSelected;
  if FTool = stTexture then
  begin
    { A face that is selected needs no click. }
    Count := 0;
    Face := -1;
    for I := 0 to FModel.NumFaces - 1 do
      if FModel.Faces[I].Selected and not FModel.Faces[I].Dead then
      begin
        Inc(Count);
        Face := I;
      end;
    if (Count = 1) and FModel.TextureOf(Face, SeesBack(Face), FHeld.Map) then
      HoldTexture(Face, FaceMiddle(FModel, Face));
    FError := '';
  end;
  if FTool = stAlong then BeginAlong;
  Changed;
end;

procedure TSketchEditor.FollowStyle;
begin
  FXRay := FModel.Style.XRay or (FModel.Style.Faces = fsWire);
  FDirty := True;
  Changed;
end;

procedure TSketchEditor.SetStyle(const Value: TSketchStyle);
begin
  if SameStyle(Value, FModel.Style) then Exit;
  FModel.Style := Value;
  FollowStyle;
end;

procedure TSketchEditor.SetUnits(const Value: TSketchUnits);
begin
  if SameUnits(Value, FModel.Units) then Exit;
  FModel.Units := Value;
  FDirty := True;
  Changed;
end;

procedure TSketchEditor.SetAbout(const Value: TSketchAbout);
begin
  if (Value.Title = FModel.About.Title) and (Value.Text = FModel.About.Text) then Exit;
  FModel.About := Value;
  FDirty := True;
  Changed;
end;

procedure TSketchEditor.SetShadows(const Value: TSketchShadows);
begin
  FModel.Shadows := Value;
  Changed;
end;

procedure TSketchEditor.AddDrawing(const Drawing: TSketchDrawing);
begin
  Cancel;
  FModel.BeginChange;
  FModel.AddDrawing(Drawing);
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.ShowDrawings(Value: Boolean);
var
  I: Integer;
  Any: Boolean;
begin
  Cancel;
  Any := False;
  for I := 0 to FModel.NumDrawings - 1 do
    Any := Any or (FModel.Drawings[I].Hidden = Value);
  if not Any then Exit;
  FModel.BeginChange;
  if Value then
    FModel.ShowDrawings
  else
    FModel.HideDrawings;
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.Undo;
begin
  if FStep.Clicks > 0 then
  begin
    Cancel;
    Exit;
  end;
  Cancel;
  FModel.Undo;
  FModel.DropPicked;
  Changed;
end;

procedure TSketchEditor.Redo;
begin
  Cancel;
  FModel.Redo;
  Changed;
end;

procedure TSketchEditor.EraseSelected;
begin
  Cancel;
  if not FModel.HasSelection then Exit;
  FModel.BeginChange;
  FModel.EraseSelected;
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.MakePart(IsGroup: Boolean; const Name: string);
begin
  Cancel;
  if not CanMakePart then Exit;
  FModel.BeginChange;
  FModel.MakePart(IsGroup, Name);
  FModel.EndChange;
  Changed;
end;

function TSketchEditor.CanMakePart: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected then Exit;
  for I := 0 to FModel.NumFaces - 1 do
    if FModel.Faces[I].Selected then Exit;
  for I := 0 to FModel.NumEdges - 1 do
    if FModel.Edges[I].Selected then Exit;
  Result := False;
end;

function TSketchEditor.HasPlaceSelected: Boolean;
var
  I: Integer;
begin
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected then Exit(True);
  Result := False;
end;

procedure TSketchEditor.Explode;
begin
  Cancel;
  if not HasPlaceSelected then Exit;
  FModel.BeginChange;
  FModel.ExplodeSelected;
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.MakeUnique;
begin
  Cancel;
  if not HasPlaceSelected then Exit;
  FModel.BeginChange;
  FModel.MakeUnique;
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.BeginStep;
begin
  Cancel;
  FModel.BeginChange;
end;

procedure TSketchEditor.EndStep;
begin
  FModel.EndChange;
  FDirty := True;
  Changed;
end;

procedure TSketchEditor.HideSelected;
begin
  if not CanMakePart then Exit;
  BeginStep;
  FModel.HideSelected;
  EndStep;
end;

procedure TSketchEditor.ShowSelected;
begin
  if not CanMakePart then Exit;
  BeginStep;
  FModel.ShowSelected;
  EndStep;
end;

procedure TSketchEditor.ShowAll;
begin
  BeginStep;
  FModel.ShowAll;
  EndStep;
end;

procedure TSketchEditor.EraseGuides;
begin
  if FModel.NumGuides = 0 then Exit;
  BeginStep;
  FModel.EraseGuides;
  EndStep;
end;

{ Section planes }

function TSketchEditor.FindSection(X, Y: Integer): Integer;
begin
  Result := FSections.Find(FModel, FView.Camera, X, Y, FXRay);
end;

function TSketchEditor.GetSelectedSection: Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FModel.NumSections - 1 do
  begin
    if not FModel.Sections[I].Selected then Continue;
    if Result >= 0 then Exit(-1);
    Result := I;
  end;
end;

{ What lies behind it from where the camera is stays. }
function TSketchEditor.NewSectionHere: TSketchSection;
var
  Way: TVector3;
begin
  Way := FView.Camera.Forward;
  if FView.Camera.Projection <> pkParallel then
    Way := Sub3(FSnap.Point, FView.Camera.Eye);
  Result := NewSection(FSnap.Point, FStep.Normal);
  if Dot3(Result.Normal, Way) < 0 then
    Result.Normal := Scale3(Result.Normal, -1);
  Result.Symbol := IntToStr(FModel.NextSection);
  Result.Name := '단면 ' + Result.Symbol;
end;

procedure TSketchEditor.PlaceSection;
var
  New: TSketchSection;
  Style: TSketchStyle;
begin
  if FSnap.Kind = skNone then Exit;
  New := NewSectionHere;
  FModel.BeginChange;
  FModel.SelectNone;
  FModel.SelectSection(FModel.AddSection(New), True);
  FModel.EndChange;
  { It would be strange not to see it. }
  Style := FModel.Style;
  Style.Sections := True;
  Style.Cuts := True;
  FModel.Style := Style;
  FDirty := True;
end;

procedure TSketchEditor.ToggleSection(Index: Integer);
begin
  Cancel;
  if (Index >= 0) and (Index = FModel.ActiveSection) then Index := -1;
  FModel.ActivateSection(Index);
  FDirty := True;
  Changed;
end;

procedure TSketchEditor.NameSection(Index: Integer; const Name, Symbol: string);
var
  Section: TSketchSection;
begin
  Section := FModel.Sections[Index];
  if (Section.Name = Name) and (Section.Symbol = Symbol) then Exit;
  Section.Name := Name;
  Section.Symbol := Symbol;
  BeginStep;
  FModel.ChangeSection(Index, Section);
  EndStep;
end;

procedure TSketchEditor.LookAtSection(Index: Integer);
begin
  FView.KeepCamera;
  FView.Camera.SetDirection(FModel.Sections[Index].Normal);
  FView.FitBounds;
end;

function TSketchEditor.GroupSection(Index: Integer): Boolean;
var
  Plane: TCutPlane;
  Content: TSketchContent;
begin
  Cancel;
  Plane := SectionPlane(FModel.Sections[Index]);
  Content := CutContent(CutModel(FModel, Plane), Plane);
  Result := Content.Edges <> nil;
  if not Result then Exit;
  BeginStep;
  FModel.SelectNone;
  FModel.SelectPlace(FModel.AddGroup(FModel.Sections[Index].Name, Content), True);
  EndStep;
end;

{ Something new on its way into the model }

function TSketchEditor.FindLetters(out Place: Integer; out Style: TLetterStyle): Boolean;
var
  I: Integer;
begin
  Place := -1;
  Style := DefaultLetters;
  Result := False;
  for I := 0 to FModel.NumPlaces - 1 do
  begin
    if FModel.Places[I].Dead or not FModel.Places[I].Selected then Continue;
    if Place >= 0 then Exit;
    Place := I;
  end;
  Result := (Place >= 0) and not FModel.Places[Place].Locked and
    TextToLetters(FModel.Parts[FModel.Places[Place].Part].Letters, Style);
end;

function TSketchEditor.SelectedLetters(out Style: TLetterStyle): Boolean;
var
  Place: Integer;
begin
  Result := FindLetters(Place, Style);
end;

function TSketchEditor.ChangeLetters(const Style: TLetterStyle): Boolean;
var
  Place: Integer;
  Old: TLetterStyle;
  Content: TSketchContent;
begin
  Result := False;
  if not FindLetters(Place, Old) then Exit;
  Content := LetterContent(Style);
  if Content.Edges = nil then Exit;
  BeginStep;
  FModel.RemakePart(Place, Content, LettersToText(Style));
  EndStep;
  Result := True;
end;

function TSketchEditor.FindAlong(out Place: Integer; out Style: TAlongStyle): Boolean;
var
  I: Integer;
begin
  Place := -1;
  Style := DefaultAlong;
  Result := False;
  for I := 0 to FModel.NumPlaces - 1 do
  begin
    if FModel.Places[I].Dead or not FModel.Places[I].Selected then Continue;
    if Place >= 0 then Exit;
    Place := I;
  end;
  Result := (Place >= 0) and AlongOf(FModel, Place, Style);
end;

function TSketchEditor.SelectedAlong(out Style: TAlongStyle): Boolean;
var
  Place: Integer;
begin
  Result := FindAlong(Place, Style);
end;

function TSketchEditor.ChangeAlong(const Style: TAlongStyle): Boolean;
var
  Place: Integer;
  Old: TAlongStyle;
begin
  Result := False;
  if not FindAlong(Place, Old) or FModel.Places[Place].Locked then Exit;
  BeginStep;
  Result := Scene3D.Sketch.Along.ChangeAlong(FModel, Place, Style);
  if Result then
    EndStep
  else
    FModel.CancelChange;
end;

function TSketchEditor.UndoAlong: Boolean;
var
  Place: Integer;
  Old: TAlongStyle;
begin
  Result := FindAlong(Place, Old) and not FModel.Places[Place].Locked;
  if not Result then Exit;
  BeginStep;
  Scene3D.Sketch.Along.UndoAlong(FModel, Place);
  EndStep;
end;

procedure TSketchEditor.PlaceLetters(const Style: TLetterStyle);
begin
  PlaceContent(False, '3D 텍스트', LetterContent(Style));
  FLoose.Letters := LettersToText(Style);
end;

procedure TSketchEditor.PlaceContent(IsGroup: Boolean; const Name: string;
  const Content: TSketchContent);
begin
  Tool := stPlace;
  FLoose.IsGroup := IsGroup;
  FLoose.Name := Name;
  FLoose.Content := Content;
  FLoose.Show := TContentShow.Create(FModel, Content, FModel.Style, 0);
end;

procedure TSketchEditor.DropLoose;
begin
  FreeAndNil(FLoose.Show);
  FLoose := Default(TLooseContent);
  FTool := stSelect;
end;

procedure TSketchEditor.Copy;
var
  Clip: TSketchClip;
begin
  Cancel;
  Clip := FModel.TakeSelected;
  if not Clip.Filled then Exit;
  FClip := Clip;
  Changed;
end;

procedure TSketchEditor.Cut;
begin
  Copy;
  EraseSelected;
end;

function TSketchEditor.CanPaste: Boolean;
begin
  Result := FClip.Filled;
end;

procedure TSketchEditor.Paste(InPlace: Boolean);
begin
  if not CanPaste then Exit;
  if not InPlace then
  begin
    PlaceClip(FClip);
    Exit;
  end;
  if not TakeIn(FClip) then Exit;
  FModel.PutClip(FClip, Vector3(0, 0, 0));
  EndStep;
end;

{ Begins a change in which the model has everything that the clip needs }
function TSketchEditor.TakeIn(var Clip: TSketchClip): Boolean;
begin
  Tool := stSelect;
  FModel.BeginChange;
  Result := FModel.AdoptClip(Clip);
  if Result then Exit;
  Cancel;
  FError := InItself;
  Changed;
end;

function TSketchEditor.PlaceClip(var Clip: TSketchClip): Boolean;
begin
  Result := TakeIn(Clip);
  if not Result then Exit;
  FTool := stPlace;
  FLoose.IsClip := True;
  FLoose.Clip := Clip;
  FLoose.Content := Clip.Content;
  FLoose.Show := TContentShow.Create(FModel, Clip.Content, FModel.Style, 0);
  Changed;
end;

procedure TSketchEditor.SoftenSelected(const Softening: TSoftening);
begin
  if (FSoftened >= 0) and (FSoftened = FModel.Revision) then
    FModel.Undo
  else
    Cancel;
  if not FModel.CanSoften then Exit;
  FModel.BeginChange;
  if FModel.SoftenSelected(Softening) then
  begin
    EndStep;
    FSoftened := FModel.Revision;
  end
  else
  begin
    FModel.CancelChange;
    FSoftened := -1;
    FDirty := True;
    Changed;
  end;
end;

procedure TSketchEditor.SelectPlaces(const Paths: array of TIndexes);
var
  Around: TIndexes;
  Place: TSketchPlace;
  I, J: Integer;

  { As far as it can be opened }
  function PathTo(const Path: TIndexes): TIndexes;
  var
    I: Integer;
  begin
    for I := 1 to High(Path) do
      if FModel.FindPlace(System.Copy(Path, 0, I), Place) and Place.Locked then
        Exit(System.Copy(Path, 0, I));
    Result := Path;
  end;

begin
  Cancel;
  if Length(Paths) = 0 then
  begin
    FModel.SelectNone;
    Changed;
    Exit;
  end;
  Around := PathTo(Paths[0]);
  SetLength(Around, High(Around));
  if not FModel.GoInto(Around) then
  begin
    FModel.SelectNone;
    FError := '높이나 너비가 없는 그룹은 편집할 수 없습니다.';
    Changed;
    Exit;
  end;
  FModel.SelectNone;
  Around := FModel.OpenPath;
  for I := 0 to High(Paths) do
  begin
    if not FModel.FindPlace(Paths[I], Place) then Continue;
    if Length(PathTo(Paths[I])) <> Length(Around) + 1 then Continue;
    J := 0;
    while (J < Length(Around)) and (Paths[I][J] = Around[J]) do
      Inc(J);
    if J = Length(Around) then FModel.SelectPlace(Paths[I][J], True);
  end;
  FDirty := True;
  Changed;
end;

function TSketchEditor.NameAt(const Path: TIndexes; const Name: string): Boolean;
begin
  Cancel;
  Result := FModel.NameAt(Path, Name);
  if Result then Changed;
end;

function TSketchEditor.HideAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
begin
  Cancel;
  Result := FModel.HideAt(Paths, Value);
  FDirty := True;
  if Result then Changed;
end;

function TSketchEditor.LockAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
begin
  Cancel;
  Result := FModel.LockAt(Paths, Value);
  FDirty := True;
  if Result then Changed;
end;

function TSketchEditor.MoveInto(const Paths: array of TIndexes; const Target: TIndexes;
  out Moved: TIndexLists): Boolean;
var
  I, Same: Integer;
  Inside: Boolean;
begin
  Cancel;
  Result := FModel.MoveInto(Paths, Target, Moved);
  FDirty := True;
  if not Result then
  begin
    { There is no need to explain it when they are there already. }
    Inside := True;
    for I := 0 to High(Paths) do
    begin
      Same := 0;
      while (Same < Length(Target)) and (Same < High(Paths[I])) and
        (Paths[I][Same] = Target[Same]) do Inc(Same);
      Inside := Inside and (Same = Length(Target)) and (Same = High(Paths[I]));
    end;
    if not Inside then
      FError := '잠긴 것과 자기 자신 안으로는 옮길 수 없습니다.';
  end;
  Changed;
end;

procedure TSketchEditor.SelectPlacesOf(Part: Integer);
begin
  Cancel;
  FModel.SelectPlacesOf(Part);
  Changed;
end;

function TSketchEditor.ReplaceSelected(Part: Integer): Integer;
begin
  Cancel;
  if not FModel.CanPut(Part) then
  begin
    FError := InItself;
    Changed;
    Exit(0);
  end;
  BeginStep;
  Result := FModel.ReplaceSelected(Part);
  if Result = 0 then Cancel else EndStep;
end;

procedure TSketchEditor.NamePart(Part: Integer; const Name: string);
begin
  if (Name = '') or (FModel.Parts[Part].Name = Name) then Exit;
  BeginStep;
  FModel.NamePart(Part, Name);
  EndStep;
end;

function TSketchEditor.PlaceForLoose: TPlace3;
begin
  if FLoose.IsClip then
  begin
    Result := NoPlace3;
    Result.Origin := Sub3(FSnap.Point, FLoose.Clip.Spot);
    Exit;
  end;
  Result.Z := FStep.Normal;
  { The side that one looks at }
  if Dot3(Result.Z, Sub3(FSnap.Point, FView.Camera.Eye)) > 0 then
    Result.Z := Scale3(Result.Z, -1);
  PlaneAxes(Result.Z, FModel.Axes, Result.X, Result.Y);
  Result.Origin := FSnap.Point;
end;

procedure TSketchEditor.PutLoose;
var
  WasClip: Boolean;
begin
  if (FSnap.Kind = skNone) or (FLoose.Show = nil) then Exit;
  WasClip := FLoose.IsClip;
  if FLoose.IsClip then
    FModel.PutClip(FLoose.Clip, PlaceForLoose.Origin)
  else
  begin
    FModel.BeginChange;
    FModel.SelectNone;
    FModel.AddPlaced(FLoose.IsGroup, FLoose.Name, FLoose.Content, PlaceForLoose,
      FLoose.Letters);
  end;
  FModel.EndChange;
  { The second click of a double click would go into it. }
  FClickTime := 0;
  Cancel;
  { It can be moved right away, as in SketchUp. }
  if WasClip then Tool := stMove;
end;

{ The ground }

function TSketchEditor.MakeTerrain: Boolean;
var
  Content: TSketchContent;
begin
  Content := ContourTerrain(SelectedContent(FModel));
  Result := Content.Faces <> nil;
  if not Result then
  begin
    FError := '높이가 다른 등고선을 두 개 이상 골라 두세요.';
    Changed;
    Exit;
  end;
  BeginStep;
  FModel.SelectNone;
  FModel.AddPlaced(True, '지형', Content, NoPlace3);
  EndStep;
end;

function TSketchEditor.FindPads: Boolean;
var
  Content: TSketchContent;
  I: Integer;
  OnlyFaces: Boolean;
begin
  Content := SelectedContent(FModel);
  { Faces that were chosen one by one say themselves what stands there. }
  OnlyFaces := True;
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected then OnlyFaces := False;
  FPads := FindFootprint(Content, False);
  if (FPads = nil) and OnlyFaces then
  begin
    for I := 0 to High(Content.Faces) do Content.Faces[I].Selected := True;
    FPads := FindFootprint(Content, True);
  end;
  FPadLevel := ContentBox(Content).Min.Z;
  Result := FPads <> nil;
end;

function TSketchEditor.PickBody: Boolean;
var
  Place, Edge, L, I: Integer;
  Way: Double;
  P: TVector3;
  Loop: TIndexes;
begin
  { All that is selected, when this is one of it }
  Place := PlaceUnder(FModel, FView.Camera, FX, FY, Way, FXRay);
  if ((FSnap.Face >= 0) and FModel.Faces[FSnap.Face].Selected) or
    ((FSnap.Face < 0) and (Place >= 0) and FModel.Places[Place].Selected) then Exit(True);
  FModel.SelectNone;
  Edge := -1;
  if FTool = stDrape then
    Edge := EdgeAt(FModel, FView.Camera, FX, FY, P, FXRay);
  if Edge >= 0 then
    FModel.SelectEdge(Edge, True)
  else if FSnap.Face >= 0 then
  begin
    { All of a loose body for a stamp, but only this face for lines }
    FModel.SelectFace(FSnap.Face, True);
    if FTool = stStamp then FModel.SelectConnected;
  end
  else if Place >= 0 then
    FModel.SelectPlace(Place, True);
  { A face alone has no lines, so its edges have to come, too. }
  if (FTool = stDrape) and (Edge < 0) and (FSnap.Face >= 0) then
    for L := 0 to High(FModel.Faces[FSnap.Face].Loops) do
    begin
      Loop := FModel.Faces[FSnap.Face].Loops[L];
      for I := 0 to High(Loop) do
        FModel.SelectEdge(FModel.EdgeBetween(Loop[I], Loop[(I + 1) mod Length(Loop)]), True);
    end;
  Result := FModel.HasSelection;
end;

{ The number of the face when only one is selected, or else -1 }
function TSketchEditor.OnlySelectedFace: Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FModel.NumFaces - 1 do
    if FModel.Faces[I].Selected then
    begin
      if Result >= 0 then Exit(-1);
      Result := I;
    end;
end;

{ Whether the ground below the mouse, or some of its faces, are selected }
function TSketchEditor.HasMarkedGround: Boolean;
var
  I: Integer;
begin
  if FSpot.Place >= 0 then Exit(FModel.Places[FSpot.Place].Selected);
  Result := True;
  for I := 0 to FModel.NumFaces - 1 do
    if FModel.Faces[I].Selected then Exit;
  Result := False;
end;

{ The next click after one that has chosen something works with the ground. }
function TSketchEditor.ClickGround: Boolean;
var
  Terrain: TTerrain;
  Rest, Lines: TSketchContent;
  Done, Marked: Boolean;
  I: Integer;
  P: TVector3;
begin
  Result := False;
  if FTool = stGrid then
  begin
    FStep.Normal := Vector3(0, 0, 1);
    FStep.Way := AxisWays[1];
    Exit;
  end;
  Result := True;
  if (FTool = stStamp) and (FPads = nil) then
  begin
    if not PickBody or not FindPads then
    begin
      FModel.SelectNone;
      FError := '바닥이 평평한 건물이나 면을 누르세요.';
    end;
    Exit;
  end;
  if FTool = stDrape then
  begin
    { A line that is not part of loose ground is another one to be used. }
    I := -1;
    if FSnap.Face < 0 then
      I := EdgeAt(FModel, FView.Camera, FX, FY, P, FXRay);
    if not FModel.HasSelection or ((I >= 0) and not FModel.Edges[I].Selected) then
    begin
      PickBody;
      Exit;
    end;
  end;
  if not FindGround(FModel, FView.Camera.RayAt(FX, FY), FSpot) then
  begin
    FError := '지형을 누르세요.';
    Exit;
  end;
  { It is selected right after it was made, and has no lines for itself. }
  if (FTool = stDrape) and (FSpot.Place >= 0) and FModel.Places[FSpot.Place].Selected then
  begin
    FModel.SelectPlace(FSpot.Place, False);
    if not FModel.HasSelection then
    begin
      FError := '지형에 입힐 선이나 면을 먼저 누르세요.';
      Exit;
    end;
  end;
  if ((FTool in [stStamp, stDrape]) and (FSpot.Place >= 0) and
    FModel.Places[FSpot.Place].Selected) or
    ((FTool in [stStamp, stDrape]) and (FSpot.Place < 0) and
    FModel.Faces[FSpot.Face].Selected) then
  begin
    FError := '지형을 누르세요.';
    Exit;
  end;
  if FTool in [stLift, stStamp] then
  begin
    { The height follows. }
    FSnap.Point := FSpot.Point;
    Exit(False);
  end;
  if (FTool = stDetail) and not HasMarkedGround then
  begin
    { One more point, or the one that is there }
    Terrain := TakeGround(FModel, FSpot, Rest);
    try
      FSnap.Point := Terrain.NearPlace(FSpot.Point,
        FView.Camera.UnitsPerPixel(FSpot.Point) * GroundReach);
    finally
      Terrain.Free;
    end;
    Exit(False);
  end;

  Lines := Default(TSketchContent);
  if FTool = stDrape then Lines := SelectedContent(FModel);
  FModel.BeginChange;
  Terrain := TakeGround(FModel, FSpot, Rest);
  try
    Done := True;
    case FTool of
      stDrape:
        begin
          Done := Terrain.Drape(Lines);
          if not Done then FError := '고른 선이 이 지형의 위나 아래에 있지 않습니다.';
        end;
      stDetail:
        begin
          Marked := False;
          for I := 0 to High(Terrain.Content.Faces) do
            if Terrain.Content.Faces[I].Selected then Marked := True;
          if Length(Terrain.Content.Faces) > MaxGridFields then
          begin
            Done := False;
            FError := '이 지형은 이미 충분히 촘촘합니다.';
          end
          else
            Terrain.Refine(Marked);
        end;
      stFlip:
        begin
          Done := Terrain.Flip(FSpot.Point);
          if not Done then FError := '여기에는 방향을 바꿀 수 있는 모서리가 없습니다.';
        end;
    end;
    if Done then PutGround(FModel, FSpot, Terrain, Rest);
  finally
    Terrain.Free;
  end;
  if Done then
  begin
    { What has been drawn is not needed any more. }
    if FTool = stDrape then FModel.SelectNone;
    FModel.EndChange;
  end
  else
    FModel.CancelChange;
  FHasTurn := False;
  FDirty := True;
end;

procedure TSketchEditor.TrackGround;
var
  Way: Double;
  Terrain: TTerrain;
  Rest: TSketchContent;
  I: Integer;
  Side: TVector3;

  function WholeFields(Size: Double): Double;
  begin
    Result := Trunc(Size / FGridStep + 1e-6 * Sign(Size)) * FGridStep;
  end;

  { The direction of an axis when it is nearly that }
  function AlongAxis(const Way: TVector3): TVector3;
  var
    J: Integer;
  begin
    Result := AxisWays[1];
    if Length3(Way) <= SamePoint then Exit;
    Result := Normalize3(Way);
    for J := 1 to 2 do
      if Abs(Dot3(Result, AxisWays[J])) > Cos(Pi / 60) then
        Exit(Scale3(AxisWays[J], Sign(Dot3(Result, AxisWays[J]))));
  end;

begin
  case FTool of
    stGrid:
      if FStep.Clicks > 0 then
      begin
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        Side := Sub3(FStep.Current, FStep.Points[0]);
        if FStep.Clicks = 1 then
        begin
          FStep.Way := AlongAxis(Side);
          FStep.Sizes[0] := WholeFields(Dot3(Side, FStep.Way));
        end;
        FStep.Sizes[1] := WholeFields(Dot3(Side, Cross3(AxisWays[3], FStep.Way)));
        FStep.Current := Add3(FStep.Points[0], Add3(Scale3(FStep.Way, FStep.Sizes[0]),
          Scale3(Cross3(AxisWays[3], FStep.Way), IfThen(FStep.Clicks > 1, FStep.Sizes[1]))));
      end;
    stLift, stStamp, stDetail:
      if FStep.Clicks > 0 then
      begin
        if not NearestOnLine(FStep.Points[0], AxisWays[3], FView.Camera.RayAt(FX, FY), Way) then
          Way := 0;
        { Where the body stands already }
        if (FTool = stStamp) and (Abs(FStep.Points[0].Z + Way - FPadLevel) <
          FView.Camera.UnitsPerPixel(FStep.Points[0]) * 8) then
          Way := FPadLevel - FStep.Points[0].Z;
        FStep.Sizes[0] := Way;
      end
      else
      begin
        FHasSpot := FindGround(FModel, FView.Camera.RayAt(FX, FY), FSpot);
        if FHasSpot then FStep.Current := FSpot.Point;
      end;
    stFlip:
      begin
        FHasTurn := False;
        if not FindGround(FModel, FView.Camera.RayAt(FX, FY), FSpot) then Exit;
        I := FModel.Revision;
        Terrain := TakeGround(FModel, FSpot, Rest);
        try
          FHasTurn := Terrain.FindFlip(FSpot.Point, FTurnA, FTurnB) and (I = FModel.Revision);
        finally
          Terrain.Free;
        end;
      end;
  end;
end;

{ What the step of a tool for the ground says }
procedure TSketchEditor.ChangeGround;
var
  Terrain: TTerrain;
  Rest: TSketchContent;
  Place: TPlace3;
  Centers: TVectors;
begin
  if FTool = stGrid then
  begin
    Place := NoPlace3;
    Place.X := FStep.Way;
    Place.Y := Cross3(AxisWays[3], FStep.Way);
    Place.Origin := Add3(FStep.Points[0], Add3(Scale3(Place.X, Min(0, FStep.Sizes[0])),
      Scale3(Place.Y, Min(0, FStep.Sizes[1]))));
    FModel.SelectNone;
    FModel.AddPlaced(True, '지형', GridTerrain(Abs(FStep.Sizes[0]), Abs(FStep.Sizes[1]),
      FGridStep), Place);
    Exit;
  end;
  FBlocked := False;
  Terrain := TakeGround(FModel, FSpot, Rest);
  try
    if FTool = stLift then
    begin
      { What is selected goes up as a whole. }
      Centers := Terrain.SelectedPoints;
      if Centers = nil then Centers := [FStep.Points[0]];
      Terrain.Lift(Centers, FReach, FStep.Sizes[0]);
    end
    else if FTool = stDetail then
      Terrain.Pull(FStep.Points[0], FStep.Sizes[0])
    else
      FBlocked := not Terrain.Stamp(FPads, FStep.Points[0].Z + FStep.Sizes[0], FMargin);
    if not FBlocked then PutGround(FModel, FSpot, Terrain, Rest);
  finally
    Terrain.Free;
  end;
end;

procedure TSketchEditor.GuideGround(Painter: TScenePainter);
const
  Sides = 48;
var
  I, J, N: Integer;
  P, Q, U, V: TVector3;
  Grown: TOutlines;

  function OnCircle(K: Integer): TVector3;
  begin
    Result := Add3(P, Vector3(FReach * Cos(K * 2 * Pi / Sides),
      FReach * Sin(K * 2 * Pi / Sides), 0));
  end;

  procedure Loop(const Path: TVectors; Level: Double);
  var
    K: Integer;
    A, B: TVector3;
  begin
    for K := 0 to High(Path) do
    begin
      A := Path[K];
      B := Path[(K + 1) mod Length(Path)];
      A.Z := Level;
      B.Z := Level;
      FTop.AddLine(A, B, PathColor, 1.6);
    end;
  end;

begin
  case FTool of
    stGrid:
      if FStep.Clicks = 1 then
        FGuide.AddLine(FStep.Points[0], FStep.Current, InkColor, 1.3)
      else if (FStep.Clicks > 1) and Changes then
      begin
        P := FStep.Points[0];
        U := Scale3(FStep.Way, FStep.Sizes[0]);
        V := Scale3(Cross3(AxisWays[3], FStep.Way), FStep.Sizes[1]);
        for J := 0 to 1 do
        begin
          { Too many lines are only the outline. }
          N := Max(1, Round(Length3(U) / FGridStep));
          if N > 200 then N := 1;
          for I := 0 to N do
          begin
            Q := Add3(P, Scale3(U, I / N));
            FGuide.AddLine(Q, Add3(Q, V), InkColor, 1);
          end;
          Q := U;
          U := V;
          V := Q;
        end;
      end;
    stDetail:
      if FStep.Clicks > 0 then
      begin
        P := FStep.Points[0];
        FTop.AddLine(P, Add3(P, Vector3(0, 0, FStep.Sizes[0])), AxisColors[3], 1.4, lpDashed);
      end;
    stLift:
      begin
        if (FStep.Clicks = 0) and not FHasSpot then Exit;
        P := FSpot.Point;
        if FStep.Clicks > 0 then P := FStep.Points[0];
        for I := 1 to Sides do
          FTop.AddLine(OnCircle(I - 1), OnCircle(I), PathColor, 1.6);
        if FStep.Clicks > 0 then
          FTop.AddLine(P, Add3(P, Vector3(0, 0, FStep.Sizes[0])), AxisColors[3], 1.4, lpDashed);
      end;
    stStamp:
      if (FPads <> nil) and (FHasSpot or (FStep.Clicks > 0)) then
      begin
        Q := FSpot.Point;
        if FStep.Clicks > 0 then
          Q.Z := FStep.Points[0].Z + FStep.Sizes[0];
        for I := 0 to High(FPads) do Loop(FPads[I], Q.Z);
        Grown := nil;
        SetLength(Grown, 1);
        Grown[0] := GrownOutline(FPads, FMargin);
        Loop(Grown[0], Q.Z);
      end;
    stFlip:
      if FHasTurn then FTop.AddLine(FTurnA, FTurnB, PathColor, 3);
  end;
end;

{ Pictures on faces }

procedure TSketchEditor.DropTexture;
begin
  FHeld := Default(THeldTexture);
  FHeld.Face := -1;
  FHeld.Pin := -1;
end;

function TSketchEditor.SeesBack(Face: Integer): Boolean;
var
  X, Y: Double;
  P: TVector3;
begin
  P := FaceMiddle(FModel, Face);
  Result := FView.Camera.Project(P, X, Y) and
    (Dot3(FModel.Faces[Face].Normal, FView.Camera.RayAt(X, Y).Direction) > 0);
end;

function TSketchEditor.HoldTexture(Face: Integer; const Spot: TVector3): Boolean;
var
  Map: TTextureMap;
  Pins: TTexturePins;
  Normal: TVector3;
  Back: Boolean;
begin
  Result := False;
  DropTexture;
  Back := SeesBack(Face);
  if not FModel.TextureOf(Face, Back, Map) then
  begin
    FError := '이 면에는 무늬가 없습니다. 무늬가 있는 재질로 먼저 칠하세요.';
    Exit;
  end;
  if Length(FModel.SurfaceOf(Face)) > 1 then
  begin
    FError := '둥근 면의 무늬는 옮길 수 없습니다. 평평한 면을 누르세요.';
    Exit;
  end;
  Normal := FModel.Faces[Face].Normal;
  if Back then Normal := Scale3(Normal, -1);
  if not PinsOf(Map, Normal, Spot, Pins) then
  begin
    FError := '이 면의 무늬는 옮길 수 없습니다. 무늬를 처음대로 되돌린 뒤 다시 해 보세요.';
    Exit;
  end;
  FHeld.Face := Face;
  FHeld.Back := Back;
  FHeld.Normal := Normal;
  FHeld.Outline := FModel.FaceVectors(Face);
  FHeld.Spot := Spot;
  FHeld.Map := Map;
  FHeld.Pins := Pins;
  Result := True;
end;

procedure TSketchEditor.FreshTexture;
var
  Map: TTextureMap;
  I, Face: Integer;
  Same: Boolean;

  function IsHere(Index: Integer): Boolean;
  begin
    Result := (Index < FModel.NumFaces) and not FModel.Faces[Index].Dead and
      SameLoop(FModel.FaceVectors(Index), FHeld.Outline);
  end;

begin
  if (FHeld.Face < 0) or (FStep.Clicks > 0) then Exit;
  Face := FHeld.Face;
  if not IsHere(Face) then
  begin
    Face := -1;
    for I := 0 to FModel.NumFaces - 1 do
      if (Face < 0) and IsHere(I) then Face := I;
  end;
  if (Face < 0) or not FModel.TextureOf(Face, FHeld.Back, Map) then
  begin
    DropTexture;
    Exit;
  end;
  FHeld.Face := Face;
  Same := Length(Map) = Length(FHeld.Map);
  for I := 0 to High(Map) do
    Same := Same and (Map[I] = FHeld.Map[I]);
  if Same then Exit;
  FHeld.Map := Map;
  if not PinsOf(Map, FHeld.Normal, FHeld.Spot, FHeld.Pins) then DropTexture;
end;

function TSketchEditor.PinHere: Integer;
const
  Reach = 9;
var
  Pin: TTexturePin;
  X, Y, Way, Nearest: Double;
begin
  Result := -1;
  Nearest := Reach;
  for Pin := Low(TTexturePin) to High(TTexturePin) do
  begin
    if not FView.Camera.Project(FHeld.Pins.Points[Pin], X, Y) then Continue;
    Way := Sqrt(Sqr(X - FX) + Sqr(Y - FY));
    if Way >= Nearest then Continue;
    Nearest := Way;
    Result := Ord(Pin);
  end;
end;

function TSketchEditor.MoveTexture(const Pins: TTexturePins): Boolean;
var
  Map: TTextureMap;
begin
  Result := MapOfPins(Pins, FHeld.Normal, Map);
  if not Result then Exit;
  FHeld.Pins := Pins;
  FHeld.Map := Map;
end;

procedure TSketchEditor.TrackTexture;
var
  Pins: TTexturePins;
  P, Old, New: TVector3;
  Way: Double;
  Ray: TRay3;
  Map: TTextureMap;
begin
  FHover := -1;
  if FStep.Clicks = 0 then
  begin
    if FHeld.Face >= 0 then
      FHeld.Pin := PinHere
    else if (FSnap.Face >= 0) and
      FModel.TextureOf(FSnap.Face, SeesBack(FSnap.Face), Map) then
      FHover := FSnap.Face;
    FSnap.Kind := skNone;
    Exit;
  end;
  FDirty := True;
  Pins := FHeld.OldPins;
  if (FHeld.Pin >= 0) and (FSnap.Kind in FixedPoints) then
    P := OnPlane(FHeld.Spot, FHeld.Normal)
  else
  begin
    FSnap.Kind := skNone;
    Ray := FView.Camera.RayAt(FX, FY);
    if RayMeetsPlane(Ray, FHeld.Spot, FHeld.Normal, Way) and (Way > 0) then
    begin
      P := Sub3(PointOnRay(Ray, Way), FStep.Points[0]);
      { The pin stays as far from the mouse as it was. }
      if FHeld.Pin >= 0 then
        P := Add3(P, Pins.Points[TTexturePin(FHeld.Pin)])
      else
        P := Add3(P, Pins.Points[tpMove]);
    end
    else
    begin
      FModel.PlaceTexture(FHeld.Face, FHeld.Back, FHeld.Map);
      Exit;
    end;
  end;
  MovePin(Pins, TTexturePin(Max(FHeld.Pin, 0)), P, FHeld.Normal, ssShift in FShift);
  { Otherwise it stays as it was the last time. }
  MoveTexture(Pins);
  FModel.PlaceTexture(FHeld.Face, FHeld.Back, FHeld.Map);
  FStep.Sizes[0] := Length3(Sub3(FHeld.Pins.Points[tpMove], FHeld.OldPins.Points[tpMove]));
  if FHeld.Pin = Ord(tpTurn) then
  begin
    Old := Sub3(FHeld.OldPins.Points[tpTurn], FHeld.OldPins.Points[tpMove]);
    New := Sub3(FHeld.Pins.Points[tpTurn], FHeld.Pins.Points[tpMove]);
    FStep.Sizes[0] := ArcTan2(Dot3(FHeld.Normal, Cross3(Old, New)), Dot3(Old, New));
  end;
end;

procedure TSketchEditor.ClickTexture;
var
  Ray: TRay3;
  Way: Double;
  Face: Integer;
begin
  if FStep.Clicks > 0 then
  begin
    FStep := Default(TToolStep);
    FStep.Face := -1;
    if CompareMem(@FHeld.Pins, @FHeld.OldPins, SizeOf(TTexturePins)) then
    begin
      FModel.CancelChange;
      FHeld.Map := FHeld.OldMap;
    end
    else
      FModel.EndChange;
    FHeld.Pin := PinHere;
    FDirty := True;
    Exit;
  end;
  Ray := FView.Camera.RayAt(FX, FY);
  Face := FSnap.Face;
  if FHeld.Face >= 0 then
  begin
    FHeld.Pin := PinHere;
    if (FHeld.Pin >= 0) or (Face = FHeld.Face) then
    begin
      if not RayMeetsPlane(Ray, FHeld.Spot, FHeld.Normal, Way) then Exit;
      FHeld.OldMap := FHeld.Map;
      FHeld.OldPins := FHeld.Pins;
      FStep.Points[0] := PointOnRay(Ray, Way);
      FStep.Clicks := 1;
      FStep.Sizes[0] := 0;
      FModel.BeginChange;
      Exit;
    end;
    DropTexture;
    if (Face >= 0) and not FModel.TextureOf(Face, SeesBack(Face), FHeld.Map) then Exit;
  end;
  if Face < 0 then
  begin
    if FSnap.Place >= 0 then
      FError := '그룹이나 컴포넌트 안의 면은 먼저 두 번 눌러 안으로 들어간 뒤 고칩니다.';
    Exit;
  end;
  if RayMeetsPlane(Ray, FaceMiddle(FModel, Face), FModel.Faces[Face].Normal, Way) then
    HoldTexture(Face, PointOnRay(Ray, Way));
  FHover := -1;
end;

procedure TSketchEditor.TypeTexture(const Values: TTypedValues);
var
  Pins: TTexturePins;
  First, Way: TVector3;
  Factor, Width, Height: Double;
begin
  if FHeld.Face < 0 then
  begin
    FError := '먼저 무늬가 있는 면을 누르세요.';
    Exit;
  end;
  Pins := FHeld.Pins;
  if FStep.Clicks > 0 then Pins := FHeld.OldPins;
  First := Pins.Points[tpMove];
  if Length(Values) = 2 then
  begin
    Width := Values[0].Value;
    Height := Values[1].Value;
    if not (Values[0].Kind in [tkNone, tkLength]) or
      not (Values[1].Kind in [tkNone, tkLength]) or (Width < 0) or (Height < 0) or
      ((Width = 0) and (Values[0].Kind = tkLength)) or
      ((Height = 0) and (Values[1].Kind = tkLength)) then
    begin
      FError := '무늬의 크기는 가로와 세로를 0보다 크게 적습니다. 예: 600,300';
      Exit;
    end;
    SizePins(Pins, Width, Height);
  end
  else if (Length(Values) = 1) and (Values[0].Kind in [tkCopies, tkParts]) then
  begin
    Factor := Values[0].Value;
    if Values[0].Kind = tkParts then Factor := 1 / Factor;
    MovePin(Pins, tpTurn, Add3(First, Scale3(Sub3(Pins.Points[tpTurn], First), Factor)),
      FHeld.Normal);
  end
  else if (Length(Values) = 1) and (Values[0].Kind = tkLength) then
    if (FStep.Clicks > 0) and (FHeld.Pin <= Ord(tpMove)) then
    begin
      Way := Sub3(FHeld.Pins.Points[tpMove], First);
      if Length3(Way) <= SamePoint then
      begin
        FError := '먼저 마우스로 방향을 정하세요.';
        Exit;
      end;
      MovePins(Pins, Scale3(Normalize3(Way), Values[0].Value));
    end
    else
      TurnPins(Pins, First, FHeld.Normal, DegToRad(Values[0].Plain))
  else
  begin
    FError := '여기에서는 쓸 수 없는 값입니다.';
    Exit;
  end;
  if not MoveTexture(Pins) then
  begin
    FError := '무늬를 이렇게 놓을 수는 없습니다.';
    Exit;
  end;
  if FModel.Changing then
    FModel.RestartChange
  else
    FModel.BeginChange;
  FModel.PlaceTexture(FHeld.Face, FHeld.Back, FHeld.Map);
  FModel.EndChange;
  FStep := Default(TToolStep);
  FStep.Face := -1;
  FHeld.Pin := -1;
  FStarted := False;
  FDirty := True;
end;

function TSketchEditor.ChangeTexture(Change: TTextureChange; Angle: Double): Boolean;
var
  Faces: TIndexes;
  I: Integer;
  Held, Back: Boolean;
  Normal: TVector3;
  Map: TTextureMap;
  Pins: TTexturePins;

  function SideOf(Face: Integer): Boolean;
  begin
    if Held then Result := FHeld.Back else Result := SeesBack(Face);
  end;

  function MaterialOf(Face: Integer; OnBack: Boolean): Integer;
  begin
    Result := FModel.Faces[Face].Paint.Front;
    if OnBack then Result := FModel.Faces[Face].Paint.Back;
  end;

  { All that look alike are painted anew together, so that a round one fits again. }
  procedure PaintAgain;
  var
    Rest, Same, Others: TIndexes;
    J, Material: Integer;
    OnBack: Boolean;
  begin
    Rest := Faces;
    while Rest <> nil do
    begin
      OnBack := SideOf(Rest[0]);
      Material := MaterialOf(Rest[0], OnBack);
      Same := nil;
      Others := nil;
      for J in Rest do
        if (SideOf(J) = OnBack) and (MaterialOf(J, OnBack) = Material) then
          Same := Same + [J]
        else
          Others := Others + [J];
      if FModel.TextureOf(Same[0], OnBack, Map) then
      begin
        FModel.PaintFaces(Same, Material, OnBack);
        Result := True;
      end;
      Rest := Others;
    end;
  end;

begin
  Result := False;
  Cancel;
  FreshTexture;
  Held := FHeld.Face >= 0;
  Faces := nil;
  if Held then
    Faces := TIndexes.Create(FHeld.Face)
  else
    for I := 0 to FModel.NumFaces - 1 do
      if FModel.Faces[I].Selected and not FModel.Faces[I].Dead then
      begin
        SetLength(Faces, Length(Faces) + 1);
        Faces[High(Faces)] := I;
      end;
  FModel.BeginChange;
  if Change = tcReset then
  begin
    PaintAgain;
    Faces := nil;
  end;
  for I := 0 to High(Faces) do
  begin
    Back := SideOf(Faces[I]);
    if not FModel.TextureOf(Faces[I], Back, Map) then Continue;
    { The faces of a round surface would not fit together any more. }
    if Length(FModel.SurfaceOf(Faces[I])) > 1 then Continue;
    Normal := FModel.Faces[Faces[I]].Normal;
    if Back then Normal := Scale3(Normal, -1);
    if Held then
      Pins := FHeld.Pins
    else if not PinsOf(Map, Normal, FaceMiddle(FModel, Faces[I]), Pins) then
      Continue;
    case Change of
      tcTurn: TurnPins(Pins, PinsCenter(Pins), Normal, DegToRad(Angle));
      tcFlipAcross: FlipPins(Pins, True);
      tcFlipUp: FlipPins(Pins, False);
    end;
    if not MapOfPins(Pins, Normal, Map) then Continue;
    FModel.PlaceTexture(Faces[I], Back, Map);
    if Held then
    begin
      { The pins go with the picture. }
      FHeld.Pins := Pins;
      FHeld.Map := Map;
    end;
    Result := True;
  end;
  if Result then
    FModel.EndChange
  else
  begin
    FModel.CancelChange;
    FError := '무늬가 있는 평평한 면을 먼저 고르세요.';
  end;
  FDirty := True;
  Changed;
end;

function TSketchEditor.GetTextureHint: string;
begin
  if FHeld.Face < 0 then
    Exit('무늬를 옮길 면을 누르세요.');
  if FStep.Clicks = 0 then
    case FHeld.Pin of
      Ord(tpMove): Result := '빨간 핀: 끌어서 무늬를 옮깁니다.';
      Ord(tpTurn): Result := '초록 핀: 끌어서 돌리고 크기를 바꿉니다. Shift = 돌리기만';
      Ord(tpStretch): Result := '파란 핀: 끌어서 높이를 늘리거나 기울입니다.';
      Ord(tpDistort): Result := '노란 핀: 끌어서 원근처럼 일그러뜨립니다.';
    else
      Result := '무늬나 핀을 끄세요. 숫자 = 돌릴 각도, 가로,세로 = 무늬 크기, 2x나 /2 = 배율, ' +
        'Enter = 끝내기';
    end
  else
    case FHeld.Pin of
      -1, Ord(tpMove): Result := '놓을 곳을 누르거나 거리를 입력하세요. Esc = 그만';
      Ord(tpTurn): Result := '놓을 곳을 누르거나 각도를 입력하세요. Shift = 돌리기만, Esc = 그만';
    else
      Result := '놓을 곳을 누르거나 무늬의 가로,세로를 입력하세요. Esc = 그만';
    end;
end;

function TSketchEditor.GetTextureMeasure: string;
begin
  Result := '';
  if FHeld.Face < 0 then Exit;
  if (FStep.Clicks > 0) and (FHeld.Pin <= Ord(tpMove)) then
    Result := LengthText(FStep.Sizes[0], FModel.Units)
  else if (FStep.Clicks > 0) and (FHeld.Pin = Ord(tpTurn)) then
    Result := AngleText(RadToDeg(FStep.Sizes[0]), FModel.Units)
  else
    Result := LengthText(PinsWidth(FHeld.Pins), FModel.Units) + ', ' +
      LengthText(PinsHeight(FHeld.Pins), FModel.Units);
end;

{ The faces whose pictures the commands change }
function TSketchEditor.TexturedFaces: TIndexes;
var
  I: Integer;
  Map: TTextureMap;
begin
  Result := nil;
  if FHeld.Face >= 0 then Exit(TIndexes.Create(FHeld.Face));
  for I := 0 to FModel.NumFaces - 1 do
    if FModel.Faces[I].Selected and not FModel.Faces[I].Dead and
      FModel.TextureOf(I, SeesBack(I), Map) then Result := Result + [I];
end;

function TSketchEditor.TextureProjected: Boolean;
var
  Faces: TIndexes;
  I: Integer;
begin
  Faces := TexturedFaces;
  Result := Faces <> nil;
  for I in Faces do
    Result := Result and FModel.IsProjected(I, SeesBack(I));
end;

function TSketchEditor.ProjectTexture(Value: Boolean): Boolean;
var
  Faces: TIndexes;
  I: Integer;
begin
  Cancel;
  Faces := TexturedFaces;
  Result := Faces <> nil;
  if not Result then Exit;
  FModel.BeginChange;
  for I in Faces do
    FModel.ProjectTexture(I, SeesBack(I), Value);
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.SetBrush(const Value: TSketchMaterial);
begin
  FBrush := Value;
  FSample := Default(TTextureSample);
  Changed;
end;

procedure TSketchEditor.ClosePart;
begin
  Cancel;
  FModel.ClosePart;
  Changed;
end;

procedure TSketchEditor.ReverseSelected;
begin
  Cancel;
  if not FModel.HasSelection then Exit;
  FModel.BeginChange;
  FModel.ReverseSelected;
  FModel.EndChange;
  Changed;
end;

procedure TSketchEditor.InvertSelection;
begin
  Cancel;
  FModel.InvertSelection;
  Changed;
end;

function TSketchEditor.HasLocked: Boolean;
var
  I: Integer;
begin
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected and FModel.Places[I].Locked then Exit(True);
  Result := False;
end;

procedure TSketchEditor.LockSelected(Value: Boolean);
begin
  if not HasPlaceSelected or not Value and not HasLocked then Exit;
  BeginStep;
  FModel.LockSelected(Value);
  EndStep;
end;

procedure TSketchEditor.MeetSelected(Rule: TMeetRule);
begin
  if not CanMakePart then Exit;
  BeginStep;
  if Scene3D.Sketch.Meet.MeetSelected(FModel, Rule) = 0 then
  begin
    Cancel;
    FError := '서로 지나가는 면이 없습니다.';
    Changed;
  end
  else
    EndStep;
end;

procedure TSketchEditor.Purge(out NumParts, NumMaterials, NumTags: Integer);
begin
  BeginStep;
  FModel.Purge(NumParts, NumMaterials, NumTags);
  if NumParts + NumMaterials + NumTags = 0 then Cancel else EndStep;
end;

function TSketchEditor.GetAxisWay(Axis: Integer): TVector3;
begin
  case Axis of
    1: Result := FModel.Axes.X;
    2: Result := FModel.Axes.Y;
  else
    Result := FModel.Axes.Z;
  end;
end;

function TSketchEditor.AxisOf(Click: Integer): Integer;
var
  Other: Integer;
begin
  Result := 1 + FStep.Turns[0] mod 3;
  if Click = 1 then Exit;
  Other := Result;
  { The one after it first, from blue on to red }
  Result := Other mod 3 + 1;
  if Odd(FStep.Turns[1]) then Result := 6 - Other - Result;
end;

function TSketchEditor.AxesHere: TPlace3;
var
  Way, Side, Rest: TVector3;
  First, Second: Integer;

  procedure Put(Axis: Integer; const Value: TVector3);
  begin
    case Axis of
      1: Result.X := Value;
      2: Result.Y := Value;
    else
      Result.Z := Value;
    end;
  end;

  { What is left of it square to the first axis }
  function Square(const Value: TVector3): TVector3;
  begin
    Result := Sub3(Value, Scale3(Way, Dot3(Value, Way)));
  end;

begin
  Result := FModel.Axes;
  if FStep.Clicks = 0 then
  begin
    Result.Origin := FSnap.Point;
    Exit;
  end;
  Result.Origin := FStep.Points[0];
  if FStep.Clicks = 1 then
    Way := Sub3(FStep.Current, FStep.Points[0])
  else
    Way := Sub3(FStep.Points[1], FStep.Points[0]);
  if Length3(Way) <= SamePoint then Exit;
  Way := Normalize3(Way);
  First := AxisOf(1);
  Second := AxisOf(2);
  Side := Vector3(0, 0, 0);
  if FStep.Clicks = 2 then
    Side := Square(Sub3(FStep.Current, FStep.Points[0]));
  { Without a second direction the blue one stays up as far as it can. }
  if Length3(Side) <= SamePoint then
  begin
    Second := 3;
    if First = 3 then Second := 1;
    Side := Square(GetAxisWay(Second));
    if Length3(Side) < 1e-6 then
    begin
      Second := 6 - First - Second;
      Side := Square(GetAxisWay(Second));
    end;
  end;
  Side := Normalize3(Side);
  Rest := Cross3(Way, Side);
  if Second <> First mod 3 + 1 then Rest := Scale3(Rest, -1);
  Put(First, Way);
  Put(Second, Side);
  Put(6 - First - Second, Rest);
end;

procedure TSketchEditor.ClickAxes;
var
  Place: TPlace3;
begin
  if (FStep.Clicks = 1) and (Length3(Sub3(FStep.Current, FStep.Points[0])) > SamePoint) then
  begin
    FStep.Points[1] := FStep.Current;
    FStep.Clicks := 2;
    Exit;
  end;
  { With two clicks at one place only the origin goes there. }
  Place := AxesHere;
  Cancel;
  PlaceAxes(Place);
  { Once is enough, as in SketchUp. }
  Tool := stSelect;
end;

procedure TSketchEditor.PlaceAxes(const Place: TPlace3);
begin
  BeginStep;
  FModel.SetAxes(Place);
  EndStep;
end;

{ As in SketchUp blue looks at the viewer, and red goes along the side that lies most level on the
  screen, to the right. Of parallel sides it is the lower one. }
function TSketchEditor.AlignAxes: Boolean;
var
  I: Integer;
  Place: TPlace3;

  procedure FindSide(const Loop: TIndexes);
  var
    J: Integer;
    A, B, Way: TVector3;
    Level, Best, X, Y, Lowest: Double;
  begin
    Best := -1;
    Lowest := 0;
    for J := 0 to High(Loop) do
    begin
      A := FModel.Points[Loop[J]];
      B := FModel.Points[Loop[(J + 1) mod Length(Loop)]];
      if Length3(Sub3(B, A)) <= SamePoint then Continue;
      Way := Normalize3(Sub3(B, A));
      Level := Dot3(Way, FView.Camera.Right);
      if Level < 0 then
      begin
        A := B;
        Way := Scale3(Way, -1);
        Level := -Level;
      end;
      if not FView.Camera.Project(A, X, Y) then Y := 0;
      if (Level < Best - 1e-6) or (Level < Best + 1e-6) and (Y < Lowest + 0.01) then Continue;
      Best := Level;
      Lowest := Y;
      Place.Origin := A;
      Place.X := Way;
    end;
  end;

begin
  Result := False;
  if FModel.NumOpen > 0 then Exit;
  for I := 0 to FModel.NumFaces - 1 do
  begin
    if FModel.Faces[I].Dead or not FModel.Faces[I].Selected then Continue;
    Place := NoPlace3;
    FindSide(FModel.Faces[I].Loops[0]);
    Place.Z := FModel.Faces[I].Normal;
    if SeesBack(I) then Place.Z := Scale3(Place.Z, -1);
    Place.Y := Cross3(Place.Z, Place.X);
    PlaceAxes(Place);
    Exit(True);
  end;
end;

procedure TSketchEditor.ResetAxes;
begin
  PlaceAxes(NoPlace3);
end;

procedure TSketchEditor.MoveAxes(const Way, Turn: TVector3);
var
  Old, Place: TPlace3;

  procedure Rotate(const Axis: TVector3; Angle: Double);
  begin
    Place.X := Rotate3(Place.X, Axis, DegToRad(Angle));
    Place.Y := Rotate3(Place.Y, Axis, DegToRad(Angle));
  end;

begin
  if FModel.NumOpen > 0 then Exit;
  Old := FModel.Axes;
  Place := Old;
  Place.Origin := PlacePoint(Old, Way);
  { In this order as in SketchUp }
  Rotate(Old.Z, Turn.Z);
  Rotate(Old.Y, Turn.Y);
  Rotate(Old.X, Turn.X);
  PlaceAxes(Place);
end;

function TSketchEditor.LockWay: TVector3;
begin
  if FLock > 0 then
    Result := AxisWays[FLock]
  else
    Result := FShiftWay;
end;

{ The plane to draw in, from what is below the mouse }
{ The plane from the first point to the mouse. An edge belongs to two faces, and so only the
  second point tells which one is meant. }
function TSketchEditor.PlaneTo(const Before: TVector3): TVector3;
var
  Way: TVector3;
  Beside: TIndexes;
  I: Integer;
begin
  Result := Before;
  Way := Sub3(FSnap.Point, FStep.Points[0]);
  if not (FSnap.Kind in FixedPoints + [skFace]) or
    (Abs(Dot3(Way, Before)) <= SamePoint * 5) then Exit;
  Beside := nil;
  if FSnap.Edge >= 0 then
    Beside := FModel.FacesAt(FSnap.Edge);
  if FSnap.Face >= 0 then
    Insert(FSnap.Face, Beside, Length(Beside));
  for I := 0 to High(Beside) do
    if Abs(Dot3(Way, FModel.Faces[Beside[I]].Normal)) <= SamePoint * 5 then
      Exit(FModel.Faces[Beside[I]].Normal);
  if Abs(Dot3(Way, AxisWays[1])) <= SamePoint then
    Result := AxisWays[1]
  else if Abs(Dot3(Way, AxisWays[2])) <= SamePoint then
    Result := AxisWays[2];
end;

function TSketchEditor.PlaneHere: TVector3;
begin
  if FLock > 0 then
    Result := AxisWays[FLock]
  else if FSnap.HasFace then
    Result := FSnap.Normal
  else if FSnap.Drawing >= 0 then
    Result := DrawingNormal(FModel.Drawings[FSnap.Drawing])
  else
    Result := OpenPlane(FView.Camera, FModel.Axes);
end;

{ The point of the mouse in a plane }
function TSketchEditor.OnPlane(const Origin, Normal: TVector3): TVector3;
var
  Way: Double;
  Ray: TRay3;
begin
  { The direction of an axis that leads out of the plane does not matter here. }
  if not (FSnap.Kind in FixedPoints) and
    (not (FSnap.Kind in [skAxisX, skAxisY, skAxisZ]) or
    (Abs(Dot3(Sub3(FSnap.Point, Origin), Normal)) > SamePoint)) then
  begin
    Ray := FView.Camera.RayAt(FX, FY);
    if RayMeetsPlane(Ray, Origin, Normal, Way) then
      Exit(PointOnRay(Ray, Way));
  end;
  Result := Sub3(FSnap.Point, Scale3(Normal, Dot3(Sub3(FSnap.Point, Origin), Normal)));
end;

function TSketchEditor.IsBody(Face: Integer): Boolean;
var
  I, J, N, Edge: Integer;
  F: TSketchFace;
begin
  F := FModel.Faces[Face];
  for I := 0 to High(F.Loops) do
  begin
    N := Length(F.Loops[I]);
    for J := 0 to N - 1 do
    begin
      Edge := FModel.EdgeBetween(F.Loops[I][J], F.Loops[I][(J + 1) mod N]);
      if (Edge < 0) or (Length(FModel.FacesAt(Edge)) < 2) then Exit(False);
    end;
  end;
  Result := True;
end;

{ Guides and dimensions }

function TSketchEditor.FindNote(X, Y: Integer; OnlyTexts: Boolean;
  out Guide, Size: Integer): Boolean;
begin
  Result := FNotes.Find(FModel, FView.Camera, X, Y, FXRay, OnlyTexts, Guide, Size);
end;

function TSketchEditor.IsEdge(const A, B: TVector3): Boolean;
var
  I: Integer;
  P, Q: TVector3;
begin
  for I := 0 to FModel.NumEdges - 1 do
  begin
    P := FModel.Points[FModel.Edges[I].A];
    Q := FModel.Points[FModel.Edges[I].B];
    if ((Length3(Sub3(P, A)) <= SamePoint) and (Length3(Sub3(Q, B)) <= SamePoint)) or
      ((Length3(Sub3(P, B)) <= SamePoint) and (Length3(Sub3(Q, A)) <= SamePoint)) then
      Exit(True);
  end;
  Result := False;
end;

{ A guide over an edge would help nobody. }
function TSketchEditor.LeavesGuide: Boolean;
begin
  Result := FMakesGuides and ((FTool <> stTape) or (Length3(FStep.Along) > 0) or
    not IsEdge(FStep.Points[0], FStep.Current));
end;

function TSketchEditor.NewGuideHere: TSketchGuide;
begin
  if FTool = stProtractor then
    Result := NewGuide(FStep.Points[0], Add3(FStep.Points[0], Scale3(Rotate3(Normalize3(
      Sub3(FStep.Points[1], FStep.Points[0])), FStep.Normal, FStep.Sizes[0]), 1000)), True)
  else if Length3(FStep.Along) > 0 then
    Result := NewGuide(FStep.Current, Add3(FStep.Current, Scale3(FStep.Along, 1000)), True)
  else
    Result := NewGuide(FStep.Points[0], FStep.Current, False);
end;

procedure TSketchEditor.TrackTape;
var
  Way: TVector3;
begin
  if FStep.Clicks = 0 then
  begin
    { An axis is something to measure from, too. }
    if not (FSnap.Kind in [skGround, skFace, skDrawing]) then Exit;
    Way := FSnap.Point;
    case AxisAt(FModel, FView.Camera, FX, FY, Way, FXRay) of
      1: FSnap.Kind := skAxisX;
      2: FSnap.Kind := skAxisY;
      3: FSnap.Kind := skAxisZ;
    else
      Exit;
    end;
    FSnap.Point := Way;
    FSnap.HasLine := True;
    FSnap.LineA := FModel.Axes.Origin;
    FSnap.LineB := AxisWays[Ord(FSnap.Kind) - Ord(skAxisX) + 1];
    FStep.Current := Way;
    Exit;
  end;
  Way := Sub3(FStep.Current, FStep.Points[0]);
  { Only how far away it is from the edge }
  Way := Sub3(Way, Scale3(FStep.Along, Dot3(Way, FStep.Along)));
  FStep.Current := Add3(FStep.Points[0], Way);
  FStep.Sizes[0] := Length3(Way);
end;

{ Whether the mouse is at a circle or an arc, and not where something else begins }
function TSketchEditor.IsRoundHere: Boolean;
var
  I: Integer;
begin
  Result := (FSnap.Edge >= 0) and (FSnap.Kind in [skEnd, skEdge]) and
    FModel.FindRound(FSnap.Edge, FRound);
  if not Result or (FSnap.Kind = skEdge) then Exit;
  for I := 0 to FModel.NumEdges - 1 do
    if not FModel.Edges[I].Soft and
      (FModel.Edges[I].Curve <> FModel.Edges[FSnap.Edge].Curve) and
      ((Length3(Sub3(FModel.Points[FModel.Edges[I].A], FSnap.Point)) <= SamePoint) or
      (Length3(Sub3(FModel.Points[FModel.Edges[I].B], FSnap.Point)) <= SamePoint)) then
      Exit(False);
end;

procedure TSketchEditor.TrackSize;
var
  At: PVector3;
  Way: TVector3;
  I, Best: Integer;
begin
  if FStep.Clicks = 1 then
    FStep.Sizes[0] := Length3(Sub3(FStep.Current, FStep.Points[0]));
  if FStep.Clicks < 2 then Exit;
  if FStep.Size.Kind = zkLength then
  begin
    At := nil;
    if FSnap.Kind in FixedPoints then At := @FSnap.Point;
    FStep.Size := AimSize(FStep.Points[0], FStep.Points[1], FView.Camera.RayAt(FX, FY),
      FLock, At);
    FStep.Size.Ends := FSizeEnds;
    FStep.Size.Along := FSizeAlong;
    Exit;
  end;
  { From the corner that is the nearest one to the mouse, because it can be followed }
  FStep.Current := OnPlane(FRound.Center, FRound.Normal);
  Way := Sub3(FStep.Current, FRound.Center);
  Best := 0;
  for I := 1 to High(FRound.Corners) do
    if Dot3(Sub3(FRound.Corners[I], FRound.Center), Way) >
      Dot3(Sub3(FRound.Corners[Best], FRound.Center), Way) + 1e-6 then Best := I;
  FStep.Size.B := FRound.Corners[Best];
  FStep.Size.A := FRound.Center;
  if FStep.Size.Kind = zkDiameter then
    FStep.Size.A := Sub3(Scale3(FRound.Center, 2), FStep.Size.B);
  FStep.Size.Way := Sub3(FStep.Current, FStep.Size.B);
end;

{ The text goes where the mouse is, as far away as the point. }
procedure TSketchEditor.TrackLabel;
var
  Way: Double;
  Ray: TRay3;
begin
  if (FStep.Clicks = 0) or FStep.Size.Fixed then Exit;
  Ray := FView.Camera.RayAt(FX, FY);
  FStep.Size.Way := Vector3(0, 0, 0);
  if ((Abs(FX - FDownX) > DragReach) or (Abs(FY - FDownY) > DragReach)) and
    RayMeetsPlane(Ray, FStep.Points[0], FView.Camera.Forward, Way) then
    FStep.Size.Way := Sub3(PointOnRay(Ray, Way), FStep.Points[0]);
end;

function TSketchEditor.TextHere: string;
begin
  with FSnap do
  begin
    if HasLine and (Kind = skEdge) then
      Exit(LengthText(Length3(Sub3(LineB, LineA)), FModel.Units));
    if Place >= 0 then
    begin
      Result := FModel.Places[Place].Name;
      if Result = '' then Result := FModel.Parts[FModel.Places[Place].Part].Name;
      if Result <> '' then Exit;
    end;
    if (Kind = skFace) and (Face >= 0) then
      Exit(AreaText(FModel.FaceArea(Face), FModel.Units));
    Result := '(' + LengthText(Point.X, FModel.Units) + ', ' +
      LengthText(Point.Y, FModel.Units) + ', ' + LengthText(Point.Z, FModel.Units) + ')';
  end;
end;

function TSketchEditor.WriteText(var Text: string): Boolean;
begin
  if not Assigned(FOnWrite) then Exit(True);
  { The button goes up in another window. }
  FPressed := False;
  FStarted := False;
  Result := FOnWrite(Text) and (Trim(Text) <> '');
end;

procedure TSketchEditor.DressSizes(IsEnds: Boolean; Ends: TSizeEnds; Along: Boolean);
var
  I: Integer;
  Found: Boolean;

  { Whether this one is selected and has to change. Size is how it looks then. }
  function Dressed(Index: Integer; out Size: TSketchSize): Boolean;
  begin
    Size := FModel.Sizes[Index];
    if not Size.Selected then Exit(False);
    if IsEnds then
    begin
      Result := Size.Ends <> Ends;
      Size.Ends := Ends;
      if Size.Kind <> zkLabel then FSizeEnds := Ends;
    end
    else
    begin
      Result := (Size.Kind = zkLength) and (Size.Along <> Along);
      if Size.Kind = zkLength then FSizeAlong := Along;
      Size.Along := Along;
    end;
  end;

var
  Size: TSketchSize;
begin
  Found := False;
  for I := 0 to FModel.NumSizes - 1 do
    if Dressed(I, Size) then Found := True;
  if not Found then Exit;
  { Their numbers can change while the step begins. }
  BeginStep;
  for I := 0 to FModel.NumSizes - 1 do
    if Dressed(I, Size) then FModel.ChangeSize(I, Size);
  EndStep;
end;

procedure TSketchEditor.EndSizes(Ends: TSizeEnds);
begin
  DressSizes(True, Ends, False);
end;

procedure TSketchEditor.LaySizes(Along: Boolean);
begin
  DressSizes(False, seArrow, Along);
end;

procedure TSketchEditor.WriteLabel(Index: Integer);
var
  Size: TSketchSize;
begin
  Size := FModel.Sizes[Index];
  if not WriteText(Size.Text) or (Size.Text = FModel.Sizes[Index].Text) then Exit;
  BeginStep;
  FModel.ChangeSize(Index, Size);
  EndStep;
end;

{ Makes the model so much larger or smaller that what was measured gets this length }
procedure TSketchEditor.ResizeModel(const Values: TTypedValues);
const
  What: array[Boolean] of string = ('모델 전체', '열려 있는 그룹이나 컴포넌트');
var
  Factor: Double;
  Inside: Boolean;
begin
  if (Length(Values) <> 1) or (Values[0].Kind <> tkLength) or
    (Values[0].Value <= SamePoint) then
  begin
    FError := '여기에서는 쓸 수 없는 값입니다.';
    Exit;
  end;
  Factor := Values[0].Value / FMeasured;
  Inside := FModel.NumOpen > 0;
  if Assigned(FOnAsk) and not FOnAsk(Format('잰 길이가 %s에서 %s가 되도록 %s의 크기를 바꿀까요?',
    [LengthText(FMeasured, FModel.Units), LengthText(Values[0].Value, FModel.Units),
    What[Inside]])) then Exit;
  Restart;
  FModel.BeginChange;
  FModel.Resize(Factor);
  FModel.EndChange;
  if not Inside then
    FollowScale(Vector3(0, 0, 0), Factor);
end;

{ Every 15 degrees the angle sticks a little. }
function TSketchEditor.GridAngle(Angle: Double): Double;
var
  Near: Double;
begin
  Result := Angle;
  if FSnap.Kind in FixedPoints then Exit;
  Near := Round(Angle * 12 / Pi) * Pi / 12;
  if Abs(Near - Angle) < Pi / 90 then
    Result := Near;
end;

{ Of the points around the selection that scale it, the one at the mouse }
procedure TSketchEditor.FindGrip;
var
  Box: TBox3;
  I, J, K: Integer;
  Size, P, Half: TVector3;
  Best, Pixels: Double;
begin
  FStep.Face := -1;
  if not FModel.HasSelection then Exit;
  Box := FModel.SelectionBox;
  Size := Sub3(Box.Max, Box.Min);
  Half := Scale3(Size, 0.5);
  Best := PointReach;
  for I := -1 to 1 do
    for J := -1 to 1 do
      for K := -1 to 1 do
      begin
        if (I = 0) and (J = 0) and (K = 0) then Continue;
        if ((I <> 0) and (Size.X < SamePoint)) or ((J <> 0) and (Size.Y < SamePoint)) or
          ((K <> 0) and (Size.Z < SamePoint)) then Continue;
        P := Add3(Box.Center, Vector3(Half.X * I, Half.Y * J, Half.Z * K));
        Pixels := PixelsFrom(FView.Camera, P, FX, FY);
        if Pixels >= Best then Continue;
        Best := Pixels;
        FStep.Face := 1;
        FStep.Points[0] := P;
        FStep.Points[1] := Sub3(Scale3(Box.Center, 2), P);
        { Which axes it scales }
        FStep.Normal := Vector3(Abs(I), Abs(J), Abs(K));
      end;
end;

{ Moves only to where no face is folded. An axis that the user holds goes before that, and
  copies fold nothing. }
procedure TSketchEditor.HoldWay;
var
  Way: TVector3;
  Distance: Double;
  Ways: Integer;
  Own: Boolean;

  { What goes does not go to where it is itself. }
  function IsOwn: Boolean;
  var
    I, J: Integer;
  begin
    Result := False;
    for I := 0 to High(FStep.Grips) do
      for J := 0 to High(FStep.Grips[I].Points) do
        if (FSnap.Edge >= 0) and ((FModel.Edges[FSnap.Edge].A = FStep.Grips[I].Points[J]) or
          (FModel.Edges[FSnap.Edge].B = FStep.Grips[I].Points[J])) then Exit(True);
    if (FStep.Grips <> nil) or FStep.Copies or
      (FSnap.Kind in [skAxisX, skAxisY, skAxisZ, skLocked]) or
      (Length3(Sub3(FSnap.Point, FStep.Points[0])) <= SamePoint) then Exit;
    if FSnap.Edge >= 0 then
      Exit(FStep.Going[FModel.Edges[FSnap.Edge].A] and FStep.Going[FModel.Edges[FSnap.Edge].B]);
    if FSnap.Kind <> skFace then Exit;
    if FSnap.Face < 0 then
      Exit((FSnap.Place >= 0) and FModel.Places[FSnap.Place].Selected);
    for I := 0 to High(FModel.Faces[FSnap.Face].Loops) do
      for J := 0 to High(FModel.Faces[FSnap.Face].Loops[I]) do
        if not FStep.Going[FModel.Faces[FSnap.Face].Loops[I][J]] then Exit;
    Result := True;
  end;

  { Where the mouse is when nothing is there: along an axis, or along where the held face
    looks, if it is close to that line, and else level }
  function OpenSpot: TVector3;
  var
    I: Integer;
    Pixels, Best, Along: Double;
    Line, Spot: TVector3;
  begin
    Result := OnPlane(FStep.Points[0], OpenPlane(FView.Camera, FModel.Axes));
    Best := PointReach;
    for I := 0 to 3 do
    begin
      Line := Vector3(Ord(I = 0), Ord(I = 1), Ord(I = 2));
      if I = 3 then Line := FStep.Side;
      if (Length3(Line) < 0.5) or
        not NearestOnLine(FStep.Points[0], Line, FView.Camera.RayAt(FX, FY), Along) then
        Continue;
      Spot := Add3(FStep.Points[0], Scale3(Line, Along));
      Pixels := PixelsFrom(FView.Camera, Spot, FX, FY);
      if Pixels >= Best then Continue;
      Best := Pixels;
      Result := Spot;
    end;
  end;

begin
  Own := IsOwn;
  if Own then
    FSnap.Kind := skNone;
  Way := FStep.Way;
  Ways := FStep.Ways;
  if FStep.Grips <> nil then
  begin
    Way := FStep.Grips[0].Way;
    Ways := 1;
    if FStep.Grips[0].Kind = gkEnd then
    begin
      Way := FStep.Grips[0].Normal;
      Ways := 2;
    end;
  end
  else if FStep.Copies or FShiftLocked or (FLock > 0) then
    Exit;
  if Ways = 3 then
  begin
    if Own then FStep.Current := OpenSpot;
  end
  else if Ways = 2 then
    FStep.Current := OnPlane(FStep.Points[0], Way)
  else if Ways = 1 then
  begin
    if FSnap.Kind in FixedPoints then
      Distance := Dot3(Sub3(FSnap.Point, FStep.Points[0]), Way)
    else if not NearestOnLine(FStep.Points[0], Way, FView.Camera.RayAt(FX, FY), Distance) then
      Distance := 0;
    FStep.Current := Add3(FStep.Points[0], Scale3(Way, Distance));
  end;
end;

{ Follows the mouse: finds the point in space and what the tool makes with it }
procedure TSketchEditor.Track;
var
  Base: TSnapBase;
  U, V, Way: TVector3;
  Distance, Nearest, Closest: Double;
  Loop: TVectors;
  I, L: Integer;
begin
  if FTool in StillTools then Exit;
  if FTool = stTexture then FreshTexture;
  { What a clip brings with it is already in the model, and is needed for the click. }
  if FModel.Changing and (FTool <> stPlace) then
  begin
    FModel.RestartChange;
    FDirty := True;
  end;
  Base := NoBase;
  if (FStep.Clicks > 0) and (FTool in [stLine, stMove, stArc, stTape, stSize, stPointArc,
    stRotated, stAxes] + TurnTools) and (not (FTool in [stSize, stPointArc, stRotated,
    stAxes] + TurnTools) or
    (FStep.Clicks = 1)) then
  begin
    Base.Used := True;
    Base.Point := FStep.Points[0];
    if FTool = stLine then Base.Trail := FStep.Trail;
    if not (FTool in [stArc] + TurnTools) and ((FLock > 0) or FShiftLocked) then
    begin
      Base.Locked := True;
      Base.Direction := LockWay;
    end;
  end;
  { What moves is not where it was, and hides nothing there. }
  FModel.Overlooks := (FTool = stMove) and (FStep.Clicks > 0) and not FStep.Copies;
  try
    FSnap := FindSnap(FModel, FView.Camera, FX, FY, Base, FXRay);
  finally
    FModel.Overlooks := False;
  end;
  FStep.Current := FSnap.Point;
  case FTool of
    stTape: TrackTape;
    stGrid..stFlip: TrackGround;
    stSection, stPlace:
      if FShiftLocked and (FLock = 0) then
        FStep.Normal := FShiftWay
      else
        FStep.Normal := PlaneHere;
    stSize: TrackSize;
    stLabel: TrackLabel;
    stFollow, stAlong: TrackFollow;
    stTexture: TrackTexture;
    stCenterArc, stPie, stPointArc: TrackArc;
    stRotated: TrackRotated;
    stFreehand: TrackTrail;
    stMirror:
      if FStep.Clicks = 0 then
        FindMirror
      else if FSnap.Kind in FixedPoints then
        FStep.Sizes[0] := Dot3(Sub3(FSnap.Point, FStep.Points[0]), FStep.Normal)
      else
      begin
        if not NearestOnLine(FStep.Points[1], FStep.Normal, FView.Camera.RayAt(FX, FY),
          Distance) then Distance := 0;
        FStep.Sizes[0] := Distance;
      end;
    stLine, stMove:
      if FStep.Clicks > 0 then
      begin
        if FTool = stMove then
          HoldWay;
        FStep.Sizes[0] := Length3(Sub3(FStep.Current, FStep.Points[0]));
      end;
    stRectangle:
      if FStep.Clicks > 0 then
      begin
        { A corner at another height stands the rectangle up. }
        if FLock = 0 then
          FStep.Normal := PlaneTo(FStep.Along);
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        PlaneAxes(FStep.Normal, FModel.Axes, U, V);
        Way := Sub3(FStep.Current, FStep.Points[0]);
        FStep.Sizes[0] := Dot3(Way, U);
        FStep.Sizes[1] := Dot3(Way, V);
      end;
    stCircle, stPolygon:
      if FStep.Clicks > 0 then
      begin
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        FStep.Sizes[0] := Length3(Sub3(FStep.Current, FStep.Points[0]));
      end;
    stArc:
      if FStep.Clicks = 1 then
      begin
        if FLock = 0 then
          FStep.Normal := PlaneTo(FStep.Along);
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        FStep.Sizes[0] := Length3(Sub3(FStep.Current, FStep.Points[0]));
      end
      else if FStep.Clicks = 2 then
      begin
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        U := Normalize3(Sub3(FStep.Points[1], FStep.Points[0]));
        V := Cross3(FStep.Normal, U);
        FStep.Sizes[0] := Dot3(Sub3(FStep.Current, FStep.Points[0]), V);
        { Half a circle }
        Distance := Length3(Sub3(FStep.Points[1], FStep.Points[0])) / 2;
        if Abs(Abs(FStep.Sizes[0]) - Distance) < Distance * 0.05 then
          FStep.Sizes[0] := Sign(FStep.Sizes[0]) * Distance;
      end;
    stCalibrate:
      begin
        { A face that covers the drawing does not matter. }
        if FStep.Clicks = 0 then
          FStep.Face := FModel.DrawingAt(FView.Camera.RayAt(FX, FY), Distance);
        if FStep.Clicks = 2 then
          FStep.Current := FStep.Points[1]
        else if FStep.Face >= 0 then
          FStep.Current := OnPlane(FModel.Drawings[FStep.Face].Origin,
            DrawingNormal(FModel.Drawings[FStep.Face]));
        if FStep.Clicks > 0 then
          FStep.Sizes[0] := Length3(Sub3(FStep.Current, FStep.Points[0]));
      end;
    stPushPull:
      if FStep.Clicks = 0 then
        FHover := FSnap.Face
      else
      begin
        Way := FModel.Faces[FStep.Face].Normal;
        Distance := 0;
        { Along an edge that goes the same way there is no place that is meant. }
        if ((FSnap.Kind in FixedPoints) and ((FSnap.Kind <> skEdge) or
          (Abs(Dot3(Sub3(FSnap.LineB, FSnap.LineA), Way)) <= SamePoint))) or
          ((FSnap.Kind = skFace) and (FSnap.Face <> FStep.Face) and
          (Length3(Cross3(FSnap.Normal, Way)) < 1e-5)) then
          Distance := Dot3(Sub3(FSnap.Point, FStep.Points[0]), Way);
        { The ground that the face lies on is behind the mouse most of the time, and nobody
          wants to pull a face to where it is. }
        if (Abs(Distance) <= SamePoint) and not NearestOnLine(FStep.Points[0], Way, FView.Camera.RayAt(FX, FY),
          Distance) then
          Distance := 0;
        if FLimit > 0 then
        begin
          if Distance < -FLimit + FView.Camera.UnitsPerPixel(FStep.Points[0]) * 6 then
            Distance := -FLimit;
        end;
        if FStep.OnlyOut then
          Distance := Max(0, Distance);
        FStep.Sizes[0] := Distance;
      end;
    stRotate, stProtractor:
      if FStep.Clicks = 0 then
        FStep.Normal := PlaneHere
      else
      begin
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        if FStep.Clicks = 2 then
        begin
          U := Sub3(FStep.Points[1], FStep.Points[0]);
          V := Cross3(FStep.Normal, U);
          Way := Sub3(FStep.Current, FStep.Points[0]);
          FStep.Sizes[0] := GridAngle(ArcTan2(Dot3(Way, V), Dot3(Way, U)));
        end;
      end;
    stScale:
      if FStep.Clicks = 0 then
        FindGrip
      else
      begin
        Way := Sub3(FStep.Points[0], FStep.Points[1]);
        Nearest := Length3(Way);
        Way := Scale3(Way, 1 / Nearest);
        if NearestOnLine(FStep.Points[1], Way, FView.Camera.RayAt(FX, FY), Distance) then
          FStep.Sizes[0] := Max(0.01, Distance / Nearest);
        if Abs(FStep.Sizes[0] * 10 - Round(FStep.Sizes[0] * 10)) < 0.15 then
          FStep.Sizes[0] := Max(0.1, Round(FStep.Sizes[0] * 10) / 10);
      end;
    stOffset:
      if FStep.Clicks = 0 then
        FHover := FSnap.Face
      else
      begin
        FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
        Loop := FStep.Line.Points;
        if FStep.Face >= 0 then Loop := FModel.FaceVectors(FStep.Face);
        Closest := MaxDouble;
        for I := 0 to High(Loop) do
        begin
          if (I = High(Loop)) and (FStep.Face < 0) and not FStep.Line.Closed then Break;
          L := (I + 1) mod Length(Loop);
          Way := Sub3(Loop[L], Loop[I]);
          Distance := EnsureRange(Dot3(Sub3(FStep.Current, Loop[I]), Way) / Dot3(Way, Way), 0, 1);
          V := Sub3(FStep.Current, Add3(Loop[I], Scale3(Way, Distance)));
          if Length3(V) > Closest + SamePoint then Continue;
          { How far it is from the line of this side. Inside is at the left. Both sides of a
            corner can be as close: then the new outline goes through the mouse. }
          Distance := Dot3(Cross3(FStep.Normal, Normalize3(Way)), Sub3(FStep.Current, Loop[I]));
          if (Length3(V) > Closest - SamePoint) and (Abs(Distance) <= Abs(Nearest)) then Continue;
          Closest := Min(Closest, Length3(V));
          Nearest := Distance;
        end;
        FStep.Sizes[0] := Nearest;
      end;
  end;
  if FModel.Changing then
    Apply;
end;

function TSketchEditor.RectanglePath: TVectors;
var
  U, V, P: TVector3;
begin
  PlaneAxes(FStep.Normal, FModel.Axes, U, V);
  P := FStep.Points[0];
  U := Scale3(U, FStep.Sizes[0]);
  V := Scale3(V, FStep.Sizes[1]);
  Result := nil;
  SetLength(Result, 4);
  Result[0] := P;
  Result[1] := Add3(P, U);
  Result[2] := Add3(Result[1], V);
  Result[3] := Add3(P, V);
end;

function TSketchEditor.CirclePath(Sides: Integer): TVectors;
var
  U, V: TVector3;
  I: Integer;
begin
  { A corner is where the mouse is. }
  U := Normalize3(Sub3(FStep.Current, FStep.Points[0]));
  if Length3(U) < 0.5 then
    PlaneAxes(FStep.Normal, FModel.Axes, U, V);
  V := Cross3(FStep.Normal, U);
  Result := nil;
  SetLength(Result, Sides);
  for I := 0 to Sides - 1 do
    Result[I] := Add3(FStep.Points[0], Add3(
      Scale3(U, FStep.Sizes[0] * Cos(I * 2 * Pi / Sides)),
      Scale3(V, FStep.Sizes[0] * Sin(I * 2 * Pi / Sides))));
end;

function TSketchEditor.ArcPath: TVectors;
begin
  if (Abs(FStep.Sizes[0]) <= SamePoint) or
    (Length3(Sub3(FStep.Points[1], FStep.Points[0])) <= SamePoint * 2) then
    Exit([FStep.Points[0], FStep.Points[1]]);
  Result := ArcBetween(FStep.Points[0], FStep.Points[1], Cross3(FStep.Normal,
    Normalize3(Sub3(FStep.Points[1], FStep.Points[0]))), FStep.Sizes[0], FArcSides);
end;

procedure TSketchEditor.AddToLasso;
var
  N: Integer;
begin
  if FLasso = nil then
  begin
    SetLength(FLasso, 1);
    FLasso[0].X := FDownX;
    FLasso[0].Y := FDownY;
  end;
  N := Length(FLasso);
  if Abs(FLasso[N - 1].X - FX) + Abs(FLasso[N - 1].Y - FY) < 2 then Exit;
  SetLength(FLasso, N + 1);
  FLasso[N].X := FX;
  FLasso[N].Y := FY;
end;

{ Of stCenterArc, stPie and stPointArc }
procedure TSketchEditor.TrackArc;
var
  U, V, Way: TVector3;
  Angle: Double;
begin
  if FStep.Clicks = 0 then
  begin
    FStep.Normal := PlaneHere;
    Exit;
  end;
  if FTool = stPointArc then
  begin
    FStep.Sizes[0] := Length3(Sub3(FStep.Current, FStep.Points[FStep.Clicks - 1]));
    Exit;
  end;
  FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
  Way := Sub3(FStep.Current, FStep.Points[0]);
  if FStep.Clicks = 1 then
  begin
    FStep.Sizes[0] := Length3(Way);
    Exit;
  end;
  U := Sub3(FStep.Points[1], FStep.Points[0]);
  V := Cross3(FStep.Normal, U);
  Angle := GridAngle(ArcTan2(Dot3(Way, V), Dot3(Way, U)));
  { It goes on beyond a half circle in the direction that it began with. }
  if (FStep.Sizes[0] > Pi / 2) and (Angle < 0) then
    Angle := Angle + 2 * Pi
  else if (FStep.Sizes[0] < -Pi / 2) and (Angle > 0) then
    Angle := Angle - 2 * Pi;
  FStep.Sizes[0] := Angle;
end;

{ The second side of the rectangle is across the first one. }
procedure TSketchEditor.TrackRotated;
var
  Way, Side: TVector3;
  I: Integer;
begin
  if FStep.Clicks = 0 then Exit;
  Way := Sub3(FStep.Current, FStep.Points[0]);
  if FStep.Clicks = 1 then
  begin
    FStep.Sizes[0] := Length3(Way);
    Exit;
  end;
  Way := Normalize3(Sub3(FStep.Points[1], FStep.Points[0]));
  FStep.Current := OnPlane(FStep.Points[1], Way);
  Side := Sub3(FStep.Current, FStep.Points[1]);
  FStep.Sizes[0] := Length3(Side);
  if (FStep.Sizes[0] <= SamePoint) or (FSnap.Kind in FixedPoints) then Exit;
  { Upright or level when it is nearly so }
  Side := Scale3(Side, 1 / FStep.Sizes[0]);
  for I := 0 to 3 do
  begin
    FStep.Along := AxisWays[3];
    if I < 3 then FStep.Along := AxisWays[I + 1];
    if I = 3 then FStep.Along := Cross3(AxisWays[3], Way);
    FStep.Along := Sub3(FStep.Along, Scale3(Way, Dot3(FStep.Along, Way)));
    if Length3(FStep.Along) < 0.01 then Continue;
    FStep.Along := Normalize3(FStep.Along);
    if Abs(Dot3(FStep.Along, Side)) < Cos(Pi / 60) then Continue;
    FStep.Sizes[0] := Abs(Dot3(Sub3(FStep.Current, FStep.Points[1]), FStep.Along));
    if Dot3(FStep.Along, Side) < 0 then FStep.Along := Scale3(FStep.Along, -1);
    FStep.Current := Add3(FStep.Points[1], Scale3(FStep.Along, FStep.Sizes[0]));
    Exit;
  end;
end;

{ Of stFreehand }
procedure TSketchEditor.TrackTrail;
begin
  if FStep.Clicks = 0 then
  begin
    FStep.Normal := PlaneHere;
    Exit;
  end;
  { Other things do not draw the line to them. }
  if not (FSnap.Kind in [skEnd, skOrigin]) then FSnap.Kind := skFace;
  FStep.Current := OnPlane(FStep.Points[0], FStep.Normal);
  if PixelsFrom(FView.Camera, FStep.Trail[High(FStep.Trail)], FX, FY) < TrailStep then Exit;
  { At the beginning it is closed. }
  if (Length(FStep.Trail) > 3) and
    (PixelsFrom(FView.Camera, FStep.Points[0], FX, FY) < PointReach) then
    FStep.Current := FStep.Points[0];
  FStep.Trail := FStep.Trail + [FStep.Current];
end;

function TSketchEditor.CenterArcPath: TVectors;
var
  U, V: TVector3;
  I, Sides: Integer;
begin
  U := Sub3(FStep.Points[1], FStep.Points[0]);
  V := Cross3(FStep.Normal, U);
  Sides := FArcSides;
  { More than a half circle would look coarse. }
  if Abs(FStep.Sizes[0]) > Pi * 1.01 then Sides := Sides * 2;
  Result := nil;
  SetLength(Result, Sides + 1);
  for I := 0 to Sides do
    Result[I] := Add3(FStep.Points[0], Add3(Scale3(U, Cos(FStep.Sizes[0] * I / Sides)),
      Scale3(V, Sin(FStep.Sizes[0] * I / Sides))));
end;

function TSketchEditor.PointArcPath: TVectors;
var
  Center, Normal, U, V, Way: TVector3;
  Turn: Double;
  I: Integer;
begin
  if not CircleThrough(FStep.Points[0], FStep.Points[1], FStep.Current, Center, Normal) then
    Exit([FStep.Points[0], FStep.Current]);
  U := Sub3(FStep.Points[0], Center);
  V := Cross3(Normal, U);
  Way := Sub3(FStep.Current, Center);
  Turn := ArcTan2(Dot3(Way, V), Dot3(Way, U));
  if Turn < 0 then Turn := Turn + 2 * Pi;
  Result := nil;
  SetLength(Result, FArcSides + 1);
  for I := 0 to FArcSides do
    Result[I] := Add3(Center, Add3(Scale3(U, Cos(Turn * I / FArcSides)),
      Scale3(V, Sin(Turn * I / FArcSides))));
  Result[FArcSides] := FStep.Current;
end;

function TSketchEditor.RotatedPath: TVectors;
var
  Side: TVector3;
begin
  Side := Scale3(Normalize3(Sub3(FStep.Current, FStep.Points[1])), FStep.Sizes[0]);
  Result := TVectors.Create(FStep.Points[0], FStep.Points[1], Add3(FStep.Points[1], Side),
    Add3(FStep.Points[0], Side));
end;

function TSketchEditor.MirrorPlane(Axis: Integer): TVectors;
var
  Box: TBox3;
  Half, U, V, Middle: TVector3;
  Margin: Double;

  { How far the box goes in a direction }
  function Reach(const Way: TVector3): Double;
  begin
    Result := Abs(Way.X) * Half.X + Abs(Way.Y) * Half.Y + Abs(Way.Z) * Half.Z;
  end;

begin
  Box := FModel.SelectionBox;
  Half := Scale3(Sub3(Box.Max, Box.Min), 0.5);
  Margin := Length3(Half) * 2 * MirrorMargin;
  Middle := Box.Center;
  if (FStep.Clicks > 0) and (Dot3(AxisWays[Axis], FStep.Normal) > 0.5) then
    Middle := Add3(Middle, Scale3(FStep.Normal, FStep.Sizes[0]));
  U := AxisWays[Axis mod 3 + 1];
  V := AxisWays[(Axis + 1) mod 3 + 1];
  U := Scale3(U, Reach(U) + Margin);
  V := Scale3(V, Reach(V) + Margin);
  Result := TVectors.Create(Sub3(Sub3(Middle, U), V), Sub3(Add3(Middle, U), V),
    Add3(Add3(Middle, U), V), Add3(Sub3(Middle, U), V));
end;

{ The plane under the mouse, as FStep.Face from 1 to 3 }
procedure TSketchEditor.FindMirror;
var
  I: Integer;
  Sheet: TVectors;
  Ray: TRay3;
  Way, Best: Double;
  P: TVector3;
begin
  FStep.Face := -1;
  if not FModel.HasSelection then Exit;
  Ray := FView.Camera.RayAt(FX, FY);
  Best := MaxDouble;
  for I := 1 to 3 do
  begin
    Sheet := MirrorPlane(I);
    if not RayMeetsPlane(Ray, Sheet[0], AxisWays[I], Way) or (Way >= Best) then Continue;
    P := Sub3(PointOnRay(Ray, Way), Sheet[0]);
    if (Dot3(P, Sub3(Sheet[1], Sheet[0])) < 0) or (Dot3(P, Sub3(Sheet[3], Sheet[0])) < 0) or
      (Dot3(P, Sub3(Sheet[1], Sheet[0])) > Sqr(Length3(Sub3(Sheet[1], Sheet[0])))) or
      (Dot3(P, Sub3(Sheet[3], Sheet[0])) > Sqr(Length3(Sub3(Sheet[3], Sheet[0])))) then
      Continue;
    Best := Way;
    FStep.Face := I;
    FStep.Points[1] := PointOnRay(Ray, Way);
  end;
end;

{ Whether the tool would do anything with the sizes that it has now }
function TSketchEditor.Changes: Boolean;
begin
  case FTool of
    stStamp, stDetail: Result := FStep.Clicks = 1;
    stRectangle, stGrid: Result := (Abs(FStep.Sizes[0]) > SamePoint) and
      (Abs(FStep.Sizes[1]) > SamePoint);
    stScale: Result := Abs(FStep.Sizes[0] - 1) > 1e-9;
    stCalibrate: Result := (FStep.Clicks = 2) and (FStep.Sizes[1] > 0);
    stRotate: Result := Abs(FStep.Sizes[0]) > 1e-9;
    { At an angle of 0 it is a guide along the first direction. }
    stProtractor: Result := FStep.Clicks = 2;
    stLabel: Result := FStep.Clicks = 1;
    stSize: Result := (FStep.Clicks = 2) and (SizeValue(FStep.Size) > SamePoint);
    stArc: Result := Length3(Sub3(FStep.Points[1], FStep.Points[0])) > SamePoint;
    stFollow, stAlong: Result := Length(FPath.Points) > 1;
    stCenterArc, stPie: Result := (FStep.Clicks = 2) and (Abs(FStep.Sizes[0]) > 1e-6);
    stPointArc, stRotated: Result := (FStep.Clicks = 2) and (FStep.Sizes[0] > SamePoint);
    stFreehand: Result := Length(FStep.Trail) > 1;
    stMirror: Result := FStep.Clicks = 1;
  else
    Result := Abs(FStep.Sizes[0]) > SamePoint;
  end;
end;

{ Does what the step says to the model }
procedure TSketchEditor.Apply;
var
  Factors: TVector3;
  Points: TIndexes;
  Places: TVectors;
  I: Integer;
begin
  FDirty := True;
  if not Changes then Exit;
  case FTool of
    stLine: FModel.DrawPath([FStep.Points[0], FStep.Current], False, False);
    stRectangle: FModel.DrawPath(RectanglePath, True, False);
    stCircle: FModel.DrawPath(CirclePath(FSides), True, True);
    stPolygon: FModel.DrawPolygon(CirclePath(FCorners));
    stArc: FModel.DrawPath(ArcPath, False, True);
    stCenterArc: FModel.DrawPath(CenterArcPath, False, True);
    stPie:
      begin
        Places := CenterArcPath;
        FModel.DrawPath(Places, False, True);
        if Abs(FStep.Sizes[0]) < 2 * Pi - 1e-6 then
          FModel.DrawPath([Places[High(Places)], FStep.Points[0], Places[0]], False, False);
      end;
    stPointArc: FModel.DrawPath(PointArcPath, False, True);
    stRotated: FModel.DrawPath(RotatedPath, True, False);
    stFreehand: FModel.DrawPath(FStep.Trail, False, True);
    stMirror:
      FModel.MirrorSelected(Add3(FStep.Points[0], Scale3(FStep.Normal, FStep.Sizes[0])),
        FStep.Normal, FStep.Copies);
    stPushPull: FModel.PushPull(FStep.Face, FStep.Sizes[0]);
    stMove:
      if FStep.Grips <> nil then
      begin
        Points := nil;
        Places := nil;
        for I := 0 to High(FStep.Grips) do
        begin
          Points := Points + FStep.Grips[I].Points;
          Places := Places + GripPlaces(FStep.Grips[I], Add3(FStep.Grips[I].Spot,
            Sub3(FStep.Current, FStep.Points[0])));
        end;
        FModel.PutPoints(Points, Places);
      end
      else if FStep.Corner > 0 then
        FModel.MovePoint(FStep.Corner - 1, Sub3(FStep.Current, FStep.Points[0]))
      else if FStep.Copies then
        FModel.CopySelected(Sub3(FStep.Current, FStep.Points[0]))
      else
        FModel.MoveSelected(Sub3(FStep.Current, FStep.Points[0]));
    stRotate: FModel.RotateSelected(FStep.Points[0], FStep.Normal, FStep.Sizes[0]);
    stScale:
      begin
        Factors := Vector3(1, 1, 1);
        if FStep.Normal.X > 0 then Factors.X := FStep.Sizes[0];
        if FStep.Normal.Y > 0 then Factors.Y := FStep.Sizes[0];
        if FStep.Normal.Z > 0 then Factors.Z := FStep.Sizes[0];
        FModel.ScaleSelected(FStep.Points[1], Factors);
      end;
    stOffset:
      if FStep.Face >= 0 then
        FModel.OffsetFace(FStep.Face, FStep.Sizes[0])
      else
        FModel.OffsetPath(FStep.Line, FStep.Normal, FStep.Sizes[0]);
    stTape, stProtractor: FModel.AddGuide(NewGuideHere);
    stSize, stLabel: FModel.AddSize(FStep.Size);
    stFollow: FBlocked := not FModel.FollowMe(FStep.Face, FPath);
    stAlong:
      begin
        I := CopyAlong(FModel, FStep.Taken, FPath, FWay.Edges, FAlong, AlongName);
        FBlocked := I < 0;
        if not FBlocked then FModel.SelectPlace(I, True);
      end;
    stGrid, stLift, stStamp, stDetail: ChangeGround;
    stCalibrate:
      FModel.ScaleDrawing(FStep.Face, FStep.Points[0], FStep.Sizes[1] / FStep.Sizes[0]);
  end;
end;

{ Moves the camera so that a drawing with a new size looks the same as before }
procedure TSketchEditor.FollowScale(const Center: TVector3; Factor: Double);
var
  Camera: TCamera3D;
begin
  Camera := FView.Camera;
  Camera.LookAt(Add3(Center, Scale3(Sub3(Camera.Eye, Center), Factor)),
    Add3(Center, Scale3(Sub3(Camera.Target, Center), Factor)), Camera.Up);
end;

{ The last click, or a typed measurement: what the step says becomes one change }
procedure TSketchEditor.Finish;
var
  Faces: Integer;
  Next: TVector3;
  Trail: TVectors;
  Measured: Double;
begin
  if not Changes then
  begin
    { Pressing twice at the same place is no line or circle, but the user can go on. }
    if not (FTool in LiveTools) then Exit;
    Cancel;
    Exit;
  end;
  if (FTool in [stTape, stProtractor]) and not LeavesGuide then
  begin
    Measured := FStep.Sizes[0];
    Cancel;
    if FTool = stTape then FMeasured := Measured;
    Changed;
    Exit;
  end;
  if (FTool = stLabel) and not WriteText(FStep.Size.Text) then
  begin
    Cancel;
    Changed;
    Exit;
  end;
  Faces := FModel.NumFaces;
  if FModel.Changing then
    FModel.RestartChange
  else
    FModel.BeginChange;
  try
    Apply;
  except
    FModel.CancelChange;
    Cancel;
    raise;
  end;
  if (FTool in [stMove, stRotate, stScale]) or (FTool = stMirror) and not FStep.Copies then
    FModel.Settle;
  if FBlocked then
  begin
    FModel.CancelChange;
    Cancel;
    if FTool = stStamp then
      FError := '자리가 지형 밖으로 나갑니다. 비탈의 너비를 줄이거나 지형 안쪽에 놓으세요.'
    else if FTool = stAlong then
      FError := Format('이 경로에는 놓을 수 없거나 복사본이 %d개보다 많아집니다.', [MaxAlong])
    else
      FError := '이 면은 그 경로를 따라갈 수 없습니다. 경로와 직각인 면을 고르세요.';
    Changed;
    Exit;
  end;
  { The copies are selected now, which can be spread in another way next. }
  if FTool = stAlong then FStep.Alone := False;
  FModel.EndChange;
  if FStep.Alone then
    FModel.MarkPicked;
  if FTool = stPushPull then
    FLastPush := FStep.Sizes[0];
  if FTool = stCalibrate then
    FollowScale(FStep.Points[0], FStep.Sizes[1] / FStep.Sizes[0]);
  Next := FStep.Current;
  FLast := FStep;
  Trail := FStep.Trail + [FStep.Points[0]];
  Cancel;
  { The selection that moved is needed to correct the move. The model's Undo brings it back. }
  FCanCorrect := not (FTool in [stSize, stLabel, stFollow, stFreehand, stAlong, stDetail] +
    GroundTools);
  { Lines go on until they close a face. }
  if (FTool = stLine) and (FModel.NumFaces <= Faces) then
  begin
    FStep.Clicks := 1;
    FStep.Points[0] := Next;
    FStep.Current := Next;
    FStep.Trail := Trail;
  end;
  Changed;
end;

procedure TSketchEditor.SelectNote(Guide, Size: Integer; Value: Boolean);
begin
  if Guide >= 0 then
    FModel.SelectGuide(Guide, Value);
  if Size >= 0 then
    FModel.SelectSize(Size, Value);
end;

{ The edges that the mouse goes over are the path, or the outline of the face below it. }
procedure TSketchEditor.BeginAlong;
var
  Near: TVector3;
  I: Integer;
begin
  FStep.Taken := nil;
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected and not FModel.Places[I].Dead and
      not FModel.Places[I].Locked then FStep.Taken := FStep.Taken + [I];
  if FStep.Taken = nil then Exit;
  Near := FModel.Places[FStep.Taken[0]].Place.Origin;
  FStep.Clicks := 1;
  case SelectedPath(FModel, Near, FPath, FWay.Edges) of
    paFound: Finish;
    paSplit:
      begin
        FStep := Default(TToolStep);
        FStep.Face := -1;
        FError := '고른 모서리가 갈라져 있습니다. 한 줄로 이어진 모서리만 고르세요.';
      end;
  else
    FModel.BeginChange;
  end;
end;

procedure TSketchEditor.TrackFollow;
var
  Edge, Face: Integer;
  Way: Double;
  Tip: TVector3;
begin
  if FStep.Clicks = 0 then
  begin
    if FTool = stFollow then FHover := FSnap.Face;
    Exit;
  end;
  FBlocked := False;
  if FTool = stAlong then
  begin
    FHover := -1;
    Edge := EdgeAt(FModel, FView.Camera, FX, FY, Tip, FXRay);
    if Edge < 0 then Exit;
    LeadAlong(FModel, Edge, FWay);
    FPath := WholePath(FModel, FWay);
    Exit;
  end;
  if FStep.Copies then
  begin
    FWay := Default(TEdgeWay);
    FPath := Default(TSketchPath);
    Face := FModel.FaceAt(FView.Camera.RayAt(FX, FY), Way);
    if (Face >= 0) and (Face <> FStep.Face) then
      FPath := OutlinePath(FModel, Face);
    Exit;
  end;
  { Beside all edges the last path stays. }
  Edge := EdgeAt(FModel, FView.Camera, FX, FY, Tip, FXRay);
  if (Edge < 0) or not LeadTo(FModel, FStep.Face, Edge, FWay) then Exit;
  FPath := PathOf(FModel, FWay, Tip, FView.Camera.UnitsPerPixel(Tip) * 8);
end;

{ The end of an edge that the mouse is at, for moving it alone. Corners of circles are not
  meant, because these move as a whole. }
procedure TSketchEditor.SelectAround(Corner: Integer);
var
  I: Integer;
begin
  for I := 0 to FModel.NumEdges - 1 do
    if not FModel.Edges[I].Dead and
      ((FModel.Edges[I].A = Corner) or (FModel.Edges[I].B = Corner)) then
      FModel.SelectEdge(I, True);
end;

function TSketchEditor.CornerHere(Edge: Integer): Integer;
begin
  Result := -1;
  if not (FTool in [stMove, stRotate]) or (Edge < 0) or
    not (FSnap.Kind in [skEnd, skOrigin]) or (FModel.Edges[Edge].Curve <> 0) then Exit;
  if Length3(Sub3(FModel.Points[FModel.Edges[Edge].A], FSnap.Point)) <= SamePoint then
    Result := FModel.Edges[Edge].A
  else if Length3(Sub3(FModel.Points[FModel.Edges[Edge].B], FSnap.Point)) <= SamePoint then
    Result := FModel.Edges[Edge].B;
end;

procedure TSketchEditor.Click;
var
  Edge, Place, Guide, Size, Section, Corner: Integer;
  Way: Double;
  P: TVector3;
  Held: Boolean;
  Taken: TIndexes;

  function CountOf(const Marks: TArray<Boolean>): Integer;
  var
    I: Integer;
  begin
    Result := 0;
    for I := 0 to High(Marks) do
      Inc(Result, Ord(Marks[I]));
  end;

begin
  Held := FCanCorrect;
  FCanCorrect := False;
  FMeasured := 0;
  FError := '';
  if FTool = stTexture then
  begin
    ClickTexture;
    Changed;
    Exit;
  end;
  { A third click measures anew. }
  if (FTool = stCalibrate) and (FStep.Clicks = 2) then
  begin
    FStep.Clicks := 0;
    Track;
  end;
  if FStep.Clicks > 0 then
  begin
    if FTool = stCalibrate then
    begin
      if FStep.Sizes[0] <= SamePoint then Exit;
      FStep.Points[1] := FStep.Current;
      FStep.Clicks := 2;
      FStep.Sizes[1] := 0;
    end
    else if FTool = stAxes then
      ClickAxes
    else if (FTool in [stArc, stPointArc, stRotated]) and (FStep.Clicks = 1) then
    begin
      if FStep.Sizes[0] <= SamePoint then Exit;
      FStep.Points[1] := FStep.Current;
      FStep.Clicks := 2;
      FStep.Sizes[0] := 0;
    end
    else if (FTool = stGrid) and (FStep.Clicks = 1) then
    begin
      if FStep.Sizes[0] <= SamePoint then Exit;
      FStep.Clicks := 2;
      FStep.Sizes[1] := 0;
    end
    else if (FTool = stSize) and (FStep.Clicks = 1) then
    begin
      if FStep.Sizes[0] <= SamePoint then Exit;
      FStep.Points[1] := FStep.Current;
      FStep.Clicks := 2;
      Track;
    end
    else if (FTool in [stRotate, stProtractor, stCenterArc, stPie]) and
      (FStep.Clicks = 1) then
    begin
      if Length3(Sub3(FStep.Current, FStep.Points[0])) <= SamePoint then Exit;
      FStep.Points[1] := FStep.Current;
      FStep.Clicks := 2;
      FStep.Sizes[0] := 0;
      if FTool = stRotate then
        FModel.BeginChange;
    end
    else if (FTool = stPushPull) and not Changes and (FLastPush <> 0) and
      (GetTickCount64 - FClickTime < DoubleClickTime) then
    begin
      { A double click goes as far as the last time. }
      FStep.Sizes[0] := FLastPush;
      if (FLimit > 0) and (FLastPush < -FLimit) then
        FStep.Sizes[0] := -FLimit;
      Finish;
    end
    else
      Finish;
    Changed;
    Exit;
  end;

  FClickTime := GetTickCount64;
  if (FTool in [stGrid..stFlip]) and ClickGround then
  begin
    Changed;
    Exit;
  end;
  case FTool of
    stPlace:
      begin
        PutLoose;
        Changed;
        Exit;
      end;
    stSection:
      begin
        PlaceSection;
        Changed;
        Exit;
      end;
    stCalibrate:
      begin
        if FStep.Face < 0 then Exit;
        FStep.Points[0] := FStep.Current;
        FStep.Clicks := 1;
        FStep.Sizes[0] := 0;
        Changed;
        Exit;
      end;
    stPushPull, stOffset:
      begin
        { What is selected counts, wherever the first click is. }
        if FTool = stOffset then
        begin
          FStep.Face := OnlySelectedFace;
          if FStep.Face >= 0 then
            FSnap.Face := FStep.Face
          else if SelectedFlatPath(FModel, FStep.Line, FStep.Normal) then
            FSnap.Face := -1
          else
            FStep.Line := Default(TSketchPath);
        end;
        if FStep.Line.Points <> nil then
        begin
          { Seen from the camera, so that the same side is always the same number }
          FLimit := 0;
          if not FStep.Line.Closed and
            (Dot3(FStep.Normal, Sub3(FStep.Line.Points[0], FView.Camera.Eye)) > 0) then
            FStep.Normal := Scale3(FStep.Normal, -1);
          FSnap.Point := OnPlane(FStep.Line.Points[0], FStep.Normal);
          FModel.BeginChange;
          FStep.Points[0] := FSnap.Point;
          FStep.Clicks := 1;
          FStep.Sizes[0] := 0;
          Changed;
          Exit;
        end;
        if FSnap.Face < 0 then Exit;
        if (FTool = stPushPull) and (Length(FModel.SurfaceOf(FSnap.Face)) > 1) then
        begin
          FCanCorrect := Held;
          FError := '둥근 면은 밀거나 당길 수 없습니다.';
          Changed;
          Exit;
        end;
        FStep.Face := FSnap.Face;
        FStep.Normal := FModel.Faces[FStep.Face].Normal;
        FStep.OnlyOut := (FTool = stPushPull) and not FModel.GoesIn(FStep.Face);
        FHover := FStep.Face;
        FLimit := 0;
        if (FTool = stPushPull) and IsBody(FStep.Face) then
          FLimit := FModel.Depth(FStep.Face);
      end;
    stFollow:
      begin
        if FSnap.Face < 0 then Exit;
        FStep.Face := FSnap.Face;
        case SelectedPath(FModel, FStep.Face, FPath) of
          paFound:
            begin
              { The path is known already, and so one click is enough. }
              FStep.Clicks := 1;
              Finish;
              Exit;
            end;
          paSplit:
            begin
              FStep.Face := -1;
              FError := '고른 모서리가 갈라져 있습니다. 한 줄로 이어진 모서리만 고르세요.';
              Changed;
              Exit;
            end;
        end;
      end;
    stAlong:
      begin
        Place := PlaceUnder(FModel, FView.Camera, FX, FY, Way, FXRay);
        if (Place < 0) or FModel.Places[Place].Locked then
        begin
          FError := '그룹이나 컴포넌트만 경로를 따라 복사할 수 있습니다.';
          if (Place >= 0) then FError := '잠긴 것은 복사할 수 없습니다.';
          Changed;
          Exit;
        end;
        FModel.SelectNone;
        FModel.SelectPlace(Place, True);
        FStep.Taken := [Place];
        FStep.Alone := True;
      end;
    stMove, stRotate:
      if not FModel.HasSelection then
      begin
        { What is below the mouse, and only for this time }
        Edge := EdgeAt(FModel, FView.Camera, FX, FY, P, FXRay);
        Section := FindSection(FX, FY);
        Corner := CornerHere(Edge);
        if (FTool = stMove) and not FStep.Copies then
          if Edge >= 0 then
            FStep.Grips := FindGrips(FModel, FView.Camera, Edge, FX, FY, P)
          else
            FStep.Grips := FindSideGrips(FModel, FView.Camera, FSnap.Face, FX, FY, P);
        if FStep.Grips <> nil then
          FSnap.Point := P
        else if (Corner >= 0) and (FTool = stMove) then
          { Nothing is selected: the corner is no edge or face. }
          FStep.Corner := Corner + 1
        else if Corner >= 0 then
          { A corner does not turn, but all that begins there does. }
          SelectAround(Corner)
        else if Edge >= 0 then
          FModel.SelectEdge(Edge, True)
        else if Section >= 0 then
          FModel.SelectSection(Section, True)
        else if FindNote(FX, FY, False, Guide, Size) then
          SelectNote(Guide, Size, True)
        else if FSnap.Face >= 0 then
          FModel.SelectSurface(FSnap.Face, True)
        else
        begin
          Place := PlaceUnder(FModel, FView.Camera, FX, FY, Way, FXRay);
          if Place < 0 then Exit;
          FModel.SelectPlace(Place, True);
        end;
        FStep.Alone := (FStep.Corner = 0) and (FStep.Grips = nil);
      end;
    stScale:
      begin
        if not FModel.HasSelection then
        begin
          if FSnap.Face >= 0 then
            FModel.SelectSurface(FSnap.Face, True)
          else if FSnap.Place >= 0 then
            FModel.SelectPlace(FSnap.Place, True);
          Changed;
          Exit;
        end;
        if FStep.Face < 0 then Exit;
        FStep.Sizes[0] := 1;
        FStep.Clicks := 1;
        FModel.BeginChange;
        Changed;
        Exit;
      end;
    stRectangle, stCircle, stPolygon:
      begin
        FStep.Normal := PlaneHere;
        FStep.Along := FStep.Normal;
      end;
    stArc, stCenterArc, stPie, stPointArc:
      begin
        FStep.Normal := PlaneHere;
        FStep.Along := FStep.Normal;
      end;
    stFreehand:
      begin
        FStep.Normal := PlaneHere;
        FStep.Trail := TVectors.Create(FSnap.Point);
      end;
    stMirror:
      begin
        if not FModel.HasSelection then
        begin
          if FSnap.Face >= 0 then
            FModel.SelectSurface(FSnap.Face, True)
          else
          begin
            Place := PlaceUnder(FModel, FView.Camera, FX, FY, Way, FXRay);
            if Place >= 0 then FModel.SelectPlace(Place, True);
          end;
          Changed;
          Exit;
        end;
        if FStep.Face < 0 then Exit;
        FStep.Normal := AxisWays[FStep.Face];
        FStep.Points[0] := FModel.SelectionBox.Center;
        FStep.Sizes[0] := 0;
        FStep.Clicks := 1;
        Changed;
        Exit;
      end;
    stTape:
      { Along an edge from anywhere but its ends }
      if FSnap.HasLine then
        FStep.Along := Normalize3(Sub3(FSnap.LineB, FSnap.LineA));
    stLabel:
      if FSnap.Kind in [skNone, skGround] then
      begin
        { Where there is nothing, the text belongs to the picture. }
        FStep.Size := NewFixedLabel(FX / FView.Camera.ViewWidth, FY / FView.Camera.ViewHeight,
          '문자');
        FStep.Clicks := 1;
        Finish;
        Exit;
      end
      else
        FStep.Size := NewLabel(FSnap.Point, Vector3(0, 0, 0), TextHere);
    stSize:
      if IsRoundHere then
      begin
        FStep.Size.Kind := zkRadius;
        if FRound.Whole then FStep.Size.Kind := zkDiameter;
        FStep.Size.Ends := FSizeEnds;
        FStep.Clicks := 2;
        Track;
        Changed;
        Exit;
      end
      else if FSnap.HasLine and (FSnap.Kind = skEdge) then
      begin
        FStep.Points[0] := FSnap.LineA;
        FStep.Points[1] := FSnap.LineB;
        FStep.Clicks := 2;
        Track;
        Changed;
        Exit;
      end;
  end;
  FStep.Points[0] := FSnap.Point;
  FStep.Clicks := 1;
  FStep.Sizes[0] := 0;
  FStep.Sizes[1] := 0;
  if FTool = stMove then
  begin
    Taken := nil;
    if FStep.Corner > 0 then
      Taken := [FStep.Corner - 1];
    FStep.Ways := FModel.WaysOf(Taken, FStep.Way);
    FStep.Going := FModel.GoingWith(Taken);
    if FSnap.HasFace and (FSnap.Kind = skFace) then
      FStep.Side := FSnap.Normal;
    { The edge between two polygons takes all of the prism along, but level. }
    if FStep.Alone and (FStep.Ways = 3) and (FSnap.Edge >= 0) and
      (FModel.Edges[FSnap.Edge].Curve = 0) and FSnap.HasLine and
      (FModel.FacesAt(FSnap.Edge) <> nil) and (CountOf(FStep.Going) > 2) then
    begin
      FStep.Ways := 2;
      FStep.Way := Normalize3(Sub3(FSnap.LineB, FSnap.LineA));
    end;
  end;
  if FTool in [stPushPull, stMove, stOffset, stFollow, stLift, stStamp, stDetail, stAlong] then
    FModel.BeginChange;
  Changed;
end;

{ Selecting and erasing }

procedure TSketchEditor.SelectAt(X, Y: Integer; Shift: TShiftState);
var
  Edge, Face, Drawing, Place, I, Guide, Size, Section: Integer;
  P: TVector3;
  Way, DrawingWay, PlaceWay: Double;
  Value: Boolean;
  Beside, Surfaces: TIndexes;
  Around: TIndexLists;
begin
  if (GetTickCount64 - FClickTime < DoubleClickTime) and (Abs(X - FDownX) < 4) and
    (Abs(Y - FDownY) < 4) then
    Inc(FClickCount)
  else
    FClickCount := 1;
  FClickTime := GetTickCount64;
  FDownX := X;
  FDownY := Y;
  if FClickCount > 2 then
  begin
    FModel.SelectConnected;
    Exit;
  end;
  if Shift * [ssShift, ssAlt] = [] then
    FModel.SelectNone;
  Edge := EdgeAt(FModel, FView.Camera, X, Y, P, FXRay);
  Section := -1;
  if Edge < 0 then Section := FindSection(X, Y);
  if Section >= 0 then
  begin
    if (FClickCount = 2) and (Shift * [ssShift, ssAlt] = []) then
    begin
      FClickTime := 0;
      FModel.SelectSection(Section, True);
      if Section = FModel.ActiveSection then
        FModel.ActivateSection(-1)
      else
        FModel.ActivateSection(Section);
      Exit;
    end;
    Value := True;
    if [ssShift, ssAlt] <= Shift then
      Value := False
    else if ssShift in Shift then
      Value := FModel.Sections[Section].Selected = (FClickCount = 2);
    FModel.SelectSection(Section, Value);
    Exit;
  end;
  { The lines of a dimension begin at the edges, but its text is there alone. }
  if FindNote(X, Y, Edge >= 0, Guide, Size) then
  begin
    Value := True;
    if [ssShift, ssAlt] <= Shift then
      Value := False
    else if ssShift in Shift then
      if Guide >= 0 then
        Value := not FModel.Guides[Guide].Selected
      else
        Value := not FModel.Sizes[Size].Selected;
    if (ssShift in Shift) and (FClickCount = 2) then Value := not Value;
    SelectNote(Guide, Size, Value);
    if (FClickCount = 2) and (Shift * [ssShift, ssAlt] = []) and (Size >= 0) and
      (FModel.Sizes[Size].Kind = zkLabel) then
    begin
      FClickTime := 0;
      WriteLabel(Size);
    end;
    Exit;
  end;
  Face := -1;
  Drawing := -1;
  Place := -1;
  if Edge < 0 then
  begin
    Face := FModel.FaceAt(FView.Camera.RayAt(X, Y), Way);
    if Face < 0 then Way := MaxDouble;
    Place := PlaceUnder(FModel, FView.Camera, X, Y, PlaceWay, FXRay);
    if Place >= 0 then
      if PlaceWay < Way * (1 - 1e-6) then
      begin
        Face := -1;
        Way := PlaceWay;
      end
      else
        Place := -1;
    Drawing := FModel.DrawingAt(FView.Camera.RayAt(X, Y), DrawingWay);
    if (Drawing >= 0) and ((Face >= 0) or (Place >= 0)) then
      if DrawingWay < Way * (1 - 1e-6) then
      begin
        Face := -1;
        Place := -1;
      end
      else
        Drawing := -1;
  end;
  if (Edge < 0) and (Face < 0) and (Place < 0) then
  begin
    { A click beside the open part goes out of it. }
    if (FModel.NumOpen > 0) and (Shift * [ssShift, ssAlt] = []) then
    begin
      FModel.ClosePart;
      FModel.SelectNone;
      FClickTime := 0;
      Exit;
    end;
    if Drawing < 0 then Exit;
  end;
  if (Place >= 0) and (FClickCount = 2) and (Shift * [ssShift, ssAlt] = []) then
  begin
    FClickTime := 0;
    FModel.SelectPlace(Place, True);
    if FModel.Places[Place].Locked then
      FError := '잠겨 있습니다. 고치려면 편집 메뉴에서 잠금을 해제하세요.'
    else if not FModel.OpenPart(Place) then
      FError := '높이나 너비가 없는 그룹은 편집할 수 없습니다.';
    Exit;
  end;
  Value := True;
  if [ssShift, ssAlt] <= Shift then
    Value := False
  else if ssShift in Shift then
  begin
    if Edge >= 0 then
      Value := not FModel.Edges[Edge].Selected
    else if Drawing >= 0 then
      Value := not FModel.Drawings[Drawing].Selected
    else if Place >= 0 then
      Value := not FModel.Places[Place].Selected
    else
      Value := not FModel.Faces[Face].Selected;
    { The first of two clicks changed it already. }
    if FClickCount = 2 then Value := not Value;
  end;
  if Drawing >= 0 then
  begin
    FModel.SelectDrawing(Drawing, Value);
    Exit;
  end;
  if Place >= 0 then
  begin
    FModel.SelectPlace(Place, Value);
    Exit;
  end;
  if Edge >= 0 then
  begin
    FModel.SelectEdge(Edge, Value);
    if FClickCount = 2 then
    begin
      Beside := FModel.FacesAt(Edge);
      for I := 0 to High(Beside) do
        FModel.SelectSurface(Beside[I], Value);
    end;
    Exit;
  end;
  FModel.SelectSurface(Face, Value);
  if FClickCount = 2 then
  begin
    { The edges around it, but not the soft ones within }
    Surfaces := FModel.AllSurfaces;
    Around := FModel.AllFacesAt;
    for I := 0 to FModel.NumEdges - 1 do
    begin
      if FModel.Edges[I].Soft then Continue;
      for Edge := 0 to High(Around[I]) do
        if Surfaces[Around[I][Edge]] = Surfaces[Face] then
        begin
          FModel.SelectEdge(I, Value);
          Break;
        end;
    end;
  end;
end;

{ To the right only what is wholly inside of the box, and to the left all that it touches }
{ To the right, or against the clock, only what is all in it is selected. }
function TSketchEditor.OnlyWhole: Boolean;
var
  I: Integer;
  Area: Double;
  P, Q: TPicturePoint;
begin
  if FTool <> stLasso then Exit(FX >= FDownX);
  Area := 0;
  P := FLasso[High(FLasso)];
  for I := 0 to High(FLasso) do
  begin
    Q := FLasso[I];
    Area := Area + P.X * Q.Y - Q.X * P.Y;
    P := Q;
  end;
  Result := Area < 0;
end;

procedure TSketchEditor.SelectBox;
var
  Frame: TPickFrame;
  Whole, Value: Boolean;
  I, J, K, N, Inside, Touching: Integer;
  Surfaces: TIndexes;
  { For each surface }
  Outside, Touched: array of Boolean;
  F: TSketchFace;
  P, Q: TVector3;

  { 2 is inside, 1 touches the box }
  function Compare(const A, B: TVector3): Integer;
  begin
    Result := LineInFrame(FView.Camera, A, B, Frame);
  end;

  { What a section plane cuts away is not there for the user. }
  function IsGone(const Face: TSketchFace): Boolean;
  var
    Box: TBox3;
    I: Integer;
  begin
    Box.Clear;
    for I := 0 to High(Face.Loops[0]) do
      Box.Include(FModel.Points[Face.Loops[0][I]]);
    Result := FModel.IsCutAway(Box);
  end;

begin
  FShownNotes := FModel.ShownNotes;
  Whole := OnlyWhole;
  if FTool = stLasso then
    Frame := LoopFrame(FLasso)
  else
    Frame := BoxFrame(FDownX, FDownY, FX, FY);
  if FShift * [ssShift, ssAlt] = [] then
    FModel.SelectNone;
  Value := not ([ssShift, ssAlt] <= FShift);
  for I := 0 to FModel.NumEdges - 1 do
  begin
    if not FModel.IsSeen(FModel.Edges[I].Hidden) or FModel.Edges[I].Off then Continue;
    if FModel.IsCutAway(FModel.Points[FModel.Edges[I].A]) and
      FModel.IsCutAway(FModel.Points[FModel.Edges[I].B]) then Continue;
    N := Compare(FModel.Points[FModel.Edges[I].A], FModel.Points[FModel.Edges[I].B]);
    if (N = 2) or ((N = 1) and not Whole) then
      FModel.SelectEdge(I, Value);
  end;
  Surfaces := FModel.AllSurfaces;
  Outside := nil;
  Touched := nil;
  SetLength(Outside, Length(Surfaces));
  SetLength(Touched, Length(Surfaces));
  for I := 0 to FModel.NumFaces - 1 do
  begin
    F := FModel.Faces[I];
    if not FModel.IsSeen(F.Hidden) or F.Paint.Off or IsGone(F) then Continue;
    Inside := 0;
    Touching := 0;
    K := Length(F.Loops[0]);
    for J := 0 to K - 1 do
    begin
      N := Compare(FModel.Points[F.Loops[0][J]], FModel.Points[F.Loops[0][(J + 1) mod K]]);
      if N = 2 then Inc(Inside);
      if N > 0 then Inc(Touching);
    end;
    if Inside < K then Outside[Surfaces[I]] := True;
    if Touching > 0 then Touched[Surfaces[I]] := True;
  end;
  for I := 0 to FModel.NumFaces - 1 do
  begin
    F := FModel.Faces[I];
    if not FModel.IsSeen(F.Hidden) or F.Paint.Off or IsGone(F) then Continue;
    if not Outside[Surfaces[I]] or (not Whole and Touched[Surfaces[I]]) then
      FModel.SelectFace(I, Value);
  end;
  for I := 0 to FModel.NumPlaces - 1 do
  begin
    if FModel.IsCutAway(FModel.PlacedBox(I)) then Continue;
    N := PlaceInFrame(FModel, FView.Camera, I, Frame);
    if (N = 2) or ((N = 1) and not Whole) then
      FModel.SelectPlace(I, Value);
  end;
  for I := 0 to FModel.NumSections - 1 do
  begin
    N := FSections.InFrame(FModel, FView.Camera, I, Frame);
    if (N = 2) or ((N = 1) and not Whole) then
      FModel.SelectSection(I, Value);
  end;
  for I := 0 to High(FShownNotes.Guides) do
  begin
    if FShownNotes.GuideOwners[I] < 0 then Continue;
    P := FShownNotes.Guides[I].B;
    Q := P;
    GuideEnds(FView.Camera, FShownNotes.Guides[I], P, Q);
    if not CutLine(FShownNotes.GuideCuts[I], P, Q) then Continue;
    N := Compare(P, Q);
    { Nobody can see where an endless one ends. }
    if FShownNotes.Guides[I].Endless then N := Min(N, 1);
    if (N = 2) or ((N = 1) and not Whole) then
      FModel.SelectGuide(FShownNotes.GuideOwners[I], Value);
  end;
  for I := 0 to High(FShownNotes.Sizes) do
  begin
    if FShownNotes.SizeOwners[I] < 0 then Continue;
    N := FNotes.SizeInFrame(FView.Camera, FShownNotes.Sizes[I], FShownNotes.Units, Frame);
    if (N = 2) or ((N = 1) and not Whole) then
      FModel.SelectSize(FShownNotes.SizeOwners[I], Value);
  end;
end;

procedure TSketchEditor.EraseAt(X, Y: Integer);
var
  Edge, Curve, Place, I, Guide, Size, Section: Integer;
  Way: Double;
  P: TVector3;
begin
  Edge := EdgeAt(FModel, FView.Camera, X, Y, P, FXRay);
  if FindNote(X, Y, Edge >= 0, Guide, Size) then
  begin
    if not FModel.Changing then
      FModel.BeginChange;
    if Guide >= 0 then
      FModel.EraseGuide(Guide)
    else
      FModel.EraseSize(Size);
    FDirty := True;
    Exit;
  end;
  Section := -1;
  if Edge < 0 then Section := FindSection(X, Y);
  if Section >= 0 then
  begin
    if not FModel.Changing then
      FModel.BeginChange;
    FModel.EraseSection(Section);
    FDirty := True;
    Exit;
  end;
  if Edge < 0 then
  begin
    { The edge of a part stands for all of it. }
    Place := PlaceUnder(FModel, FView.Camera, X, Y, Way, FXRay);
    if (Place < 0) or (Way > 0) or FModel.Places[Place].Locked then Exit;
    if not FModel.Changing then
      FModel.BeginChange;
    FModel.SelectNone;
    FModel.SelectPlace(Place, True);
    FModel.EraseSelected;
    FDirty := True;
    Exit;
  end;
  if not FModel.Changing then
    FModel.BeginChange;
  Curve := FModel.Edges[Edge].Curve;
  if Curve = 0 then
    FModel.EraseEdge(Edge)
  else
    for I := 0 to FModel.NumEdges - 1 do
      if FModel.Edges[I].Curve = Curve then
        FModel.EraseEdge(I);
  FDirty := True;
end;

{ With Ctrl or Command it takes the material from there. With Shift all that has the same one
  here gets the new one, with Alt only what is connected by faces with it, and with both what
  is connected at all. What is selected is painted together. }
procedure TSketchEditor.PaintAt(X, Y: Integer; Shift: TShiftState);
var
  Ray: TRay3;
  Way, PlaceWay: Double;
  Face, Place, Edge, Material, Old, I, Guide, Size: Integer;
  Surface, Behind: TIndexes;
  Back, OnEdge, OnNote, Alone: Boolean;
  P: TVector3;
  Sample: TTextureSample;
begin
  Ray := FView.Camera.RayAt(X, Y);
  if Shift * [ssCtrl, ssCommand] <> [] then
  begin
    Material := FModel.MaterialAt(Ray, Sample);
    if Material < 0 then Exit;
    if Material = 0 then
      Brush := Default(TSketchMaterial)
    else
      Brush := FModel.Materials[Material];
    FSample := Sample;
    Exit;
  end;
  Face := FModel.FaceAt(Ray, Way);
  Place := FModel.PlaceAt(Ray, PlaceWay);
  if (Face >= 0) and (Place >= 0) then
    if PlaceWay < Way * (1 - 1e-6) then
      Face := -1
    else
      Place := -1;
  Edge := EdgeAt(FModel, FView.Camera, X, Y, P, FXRay);
  Alone := Shift * [ssShift, ssAlt] = [];
  OnEdge := (Edge >= 0) and FModel.Edges[Edge].Selected and Alone;
  OnNote := Alone and FindNote(X, Y, True, Guide, Size) and (Size >= 0);
  if (Face < 0) and (Place < 0) and not OnEdge and not OnNote then Exit;
  if (Place >= 0) and FModel.Places[Place].Locked and not OnEdge and not OnNote then Exit;
  Back := (Face >= 0) and (Dot3(FModel.Faces[Face].Normal, Ray.Direction) > 0);
  FModel.BeginChange;
  Material := FModel.FindSame(FBrush);
  if (Material = 0) and (FBrush.Name <> '') then
  begin
    Material := FModel.AddMaterial(FBrush);
    FBrush := FModel.Materials[Material];
  end;
  if (ssAlt in Shift) and (Face >= 0) then
  begin
    { Each one on the side that looks like the one that was clicked }
    Old := FModel.Faces[Face].Paint.Front;
    if Back then Old := FModel.Faces[Face].Paint.Back;
    Surface := nil;
    Behind := nil;
    for I in FModel.FacesLike(Face, Back, ssShift in Shift) do
    begin
      if (FModel.Faces[I].Paint.Front = Old) and not (Back and (I = Face)) then
        Surface := Surface + [I];
      if (FModel.Faces[I].Paint.Back = Old) and ((Old > 0) or Back and (I = Face)) then
        Behind := Behind + [I];
    end;
    FModel.PaintFaces(Surface, Material, False, FSample, Face);
    FModel.PaintFaces(Behind, Material, True, FSample, Face);
  end
  else if ssShift in Shift then
  begin
    if Place >= 0 then
      Old := FModel.Places[Place].Paint
    else if Back then
      Old := FModel.Faces[Face].Paint.Back
    else
      Old := FModel.Faces[Face].Paint.Front;
    Surface := nil;
    Behind := nil;
    for I := 0 to FModel.NumFaces - 1 do
    begin
      if FModel.Faces[I].Dead then Continue;
      if FModel.Faces[I].Paint.Front = Old then Surface := Surface + [I];
      { Without a material the back is only painted when it is clicked. }
      if (FModel.Faces[I].Paint.Back = Old) and ((Old > 0) or Back) then
        Behind := Behind + [I];
    end;
    FModel.PaintFaces(Surface, Material, False, FSample, Face);
    FModel.PaintFaces(Behind, Material, True, FSample, Face);
    for I := 0 to FModel.NumPlaces - 1 do
      if (FModel.Places[I].Paint = Old) and ((Old > 0) or (Place >= 0)) and
        not FModel.Places[I].Locked then
        FModel.PaintPlace(I, Material);
  end
  else if OnNote and not FModel.Sizes[Size].Selected then
    FModel.PaintSize(Size, Material)
  else if OnNote or OnEdge or ((Face >= 0) and FModel.Faces[Face].Selected) or
    ((Place >= 0) and FModel.Places[Place].Selected) then
    FModel.PaintSelected(Material, Back, FSample)
  else if Face >= 0 then
    FModel.PaintFaces(FModel.SurfaceOf(Face), Material, Back, FSample, Face)
  else
    FModel.PaintPlace(Place, Material);
  FModel.EndChange;
  FDirty := True;
end;

{ Tags }

function TSketchEditor.GetTag: Integer;
begin
  Result := FTag;
  if Result > FModel.NumTags then Result := 0;
end;

procedure TSketchEditor.SetTag(Value: Integer);
begin
  if Value = FTag then Exit;
  FTag := Value;
  if FTool = stTag then Changed;
end;

{ What the tool stSelect would select there }
function TSketchEditor.TaggedAt(X, Y: Integer; out Index: Integer): TTaggedKind;
var
  P: TVector3;
  Way, PlaceWay: Double;
  Guide, Size, Place: Integer;
begin
  Index := EdgeAt(FModel, FView.Camera, X, Y, P, FXRay);
  Result := mkEdge;
  if FindNote(X, Y, Index >= 0, Guide, Size) then
  begin
    Index := Max(Guide, Size);
    if Guide >= 0 then Exit(mkGuide);
    Exit(mkSize);
  end;
  if Index >= 0 then Exit;
  Index := FindSection(X, Y);
  if Index >= 0 then Exit(mkSection);
  Index := FModel.FaceAt(FView.Camera.RayAt(X, Y), Way);
  Place := PlaceUnder(FModel, FView.Camera, X, Y, PlaceWay, FXRay);
  if (Place >= 0) and ((Index < 0) or (PlaceWay < Way * (1 - 1e-6))) then
  begin
    Index := Place;
    Exit(mkPlace);
  end;
  if Index >= 0 then Exit(mkFace);
  Result := mkNone;
end;

function TSketchEditor.TagOf(Kind: TTaggedKind; Index: Integer): Integer;
begin
  case Kind of
    mkEdge: Result := FModel.Edges[Index].Tag;
    mkFace: Result := FModel.Faces[Index].Paint.Tag;
    mkPlace: Result := FModel.Places[Index].Tag;
    mkGuide: Result := FModel.Guides[Index].Tag;
    mkSize: Result := FModel.Sizes[Index].Tag;
    mkSection: Result := FModel.Sections[Index].Tag;
  else
    Result := -1;
  end;
end;

procedure TSketchEditor.TagAt(X, Y: Integer; Shift: TShiftState);
var
  Kind: TTaggedKind;
  Index, Old: Integer;
begin
  Kind := TaggedAt(X, Y, Index);
  if Kind = mkNone then Exit;
  Old := TagOf(Kind, Index);
  if Shift * [ssCtrl, ssCommand] <> [] then
  begin
    FTag := Old;
    Exit;
  end;
  FModel.BeginChange;
  if ssShift in Shift then
    FModel.ReplaceTag(Old, Tag)
  else if (ssAlt in Shift) and (Kind = mkPlace) then
    FModel.TagPlacesOf(FModel.Places[Index].Part, Tag)
  else
  begin
    FModel.SelectNone;
    case Kind of
      mkEdge: FModel.SelectEdge(Index, True);
      mkFace: FModel.SelectSurface(Index, True);
      mkPlace: FModel.SelectPlace(Index, True);
      mkGuide: SelectNote(Index, -1, True);
      mkSize: SelectNote(-1, Index, True);
      mkSection: FModel.SelectSection(Index, True);
    end;
    FModel.TagSelected(Tag);
    FModel.SelectNone;
  end;
  FModel.EndChange;
  FDirty := True;
  TrackTag;
end;

procedure TSketchEditor.TrackTag;
var
  Kind: TTaggedKind;
  Index: Integer;
begin
  Kind := TaggedAt(FX, FY, Index);
  FTagUnder := TagOf(Kind, Index);
end;

{ Solids }

function TSketchEditor.FirstSolid: Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected then
    begin
      if Result >= 0 then Exit(-1);
      Result := I;
    end;
  if (Result >= 0) and FModel.Places[Result].Locked then Result := -1;
  if (Result >= 0) and not IsSolid(FModel.Parts[FModel.Places[Result].Part].Content) then
    Result := -1;
end;

function TSketchEditor.Combine(First, Second: Integer): Boolean;
const
  Tools: array[stShell..stSplit] of TSolidTool = (soShell, soIntersect, soUnion, soSubtract,
    soTrim, soSplit);
begin
  Result := False;
  if FModel.Places[First].Locked or FModel.Places[Second].Locked then
  begin
    FError := '잠긴 솔리드는 고칠 수 없습니다.';
    Exit;
  end;
  case CombinePlaces(FModel, First, Second, Tools[FTool]) of
    saDone: Result := True;
    saNoSolid: FError := '솔리드가 아닙니다. 빈틈없이 닫힌 그룹이나 컴포넌트를 누르세요.';
    saApart: FError := '두 솔리드가 겹치지 않습니다.';
  else
    FError := '두 솔리드의 면이 너무 가까이 있어 계산할 수 없습니다. 하나를 조금 옮겨 보세요.';
  end;
end;

procedure TSketchEditor.CombineSelected;
var
  Left: TIndexes;
  I: Integer;
begin
  Left := nil;
  for I := 0 to FModel.NumPlaces - 1 do
    if FModel.Places[I].Selected then
    begin
      if FModel.Places[I].Locked or
        not IsSolid(FModel.Parts[FModel.Places[I].Part].Content) then Exit;
      Insert(I, Left, Length(Left));
    end;
  if Length(Left) < 2 then Exit;
  FModel.BeginChange;
  for I := 1 to High(Left) do
  begin
    { What was made is the last one. }
    if not Combine(Left[0], Left[I]) then
    begin
      FModel.CancelChange;
      Exit;
    end;
    Left[0] := FModel.NumPlaces - 1;
  end;
  FModel.EndChange;
  FDirty := True;
end;

procedure TSketchEditor.TrackSolid;
var
  Way, FaceWay: Double;
  Version: Integer;
begin
  FUnder := PlaceUnder(FModel, FView.Camera, FX, FY, Way, FXRay);
  if FUnder < 0 then Exit;
  { Zero is an edge, which is seen. }
  if (Way > 0) and (FModel.FaceAt(FView.Camera.RayAt(FX, FY), FaceWay) >= 0) and
    (FaceWay < Way * (1 - 1e-6)) then
  begin
    FUnder := -1;
    Exit;
  end;
  Version := FModel.Parts[FModel.Places[FUnder].Part].Version;
  if Version = FUnderVersion then Exit;
  FUnderVersion := Version;
  FUnderSolid := IsSolid(FModel.Parts[FModel.Places[FUnder].Part].Content);
end;

procedure TSketchEditor.SolidAt(X, Y: Integer);
var
  First: Integer;
begin
  FError := '';
  TrackSolid;
  if FUnder < 0 then
  begin
    FModel.SelectNone;
    Exit;
  end;
  if not FUnderSolid then
  begin
    FError := '솔리드가 아닙니다. 빈틈없이 닫힌 그룹이나 컴포넌트를 누르세요.';
    Exit;
  end;
  First := FirstSolid;
  if First = FUnder then Exit;
  if First < 0 then
  begin
    FModel.SelectNone;
    FModel.SelectPlace(FUnder, True);
    Exit;
  end;
  FModel.BeginChange;
  if Combine(First, FUnder) then
    FModel.EndChange
  else
    FModel.CancelChange;
  FUnder := -1;
  FDirty := True;
end;

function TSketchEditor.GetSolidHint: string;
begin
  if (FUnder >= 0) and not FUnderSolid then
    Exit('이것은 솔리드가 아닙니다. 빈틈없이 닫힌 그룹이나 컴포넌트만 쓸 수 있습니다.');
  if FirstSolid < 0 then
    case FTool of
      stShell: Result := '바깥 껍질만 남길 첫 번째 솔리드를 누르세요. 안쪽의 빈 곳은 채워집니다.';
      stIntersect: Result := '겹친 부분만 남길 첫 번째 솔리드를 누르세요.';
      stUnion: Result := '하나로 합칠 첫 번째 솔리드를 누르세요.';
      stSubtract: Result := '빼낼 모양이 되는 솔리드를 먼저 누르세요. 이 솔리드는 없어집니다.';
      stTrim: Result := '자르는 데 쓸 솔리드를 먼저 누르세요. 이 솔리드는 그대로 남습니다.';
    else
      Result := '겹친 곳에서 나눌 첫 번째 솔리드를 누르세요.';
    end
  else
    case FTool of
      stSubtract: Result := '그 모양만큼 파낼 솔리드를 누르세요.';
      stTrim: Result := '잘라 낼 솔리드를 누르세요. 이어서 여러 개를 자를 수 있습니다.';
      stSplit: Result := '함께 나눌 두 번째 솔리드를 누르세요.';
    else
      Result := '다음 솔리드를 누르세요. 이어서 여러 개를 누를 수 있습니다.';
    end;
  Result := Result + ' Esc = 처음부터';
end;

{ The mouse }

procedure TSketchEditor.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button <> mbLeft) or (FTool = stNone) or (FView.Dragging <> snNone) then Exit;
  FX := X;
  FY := Y;
  FShift := Shift;
  FPressed := True;
  FStarted := False;
  case FTool of
    stSelect, stLasso:
      begin
        FLasso := nil;
        SelectAt(X, Y, Shift);
      end;
    stErase: EraseAt(X, Y);
    stPaint: PaintAt(X, Y, Shift);
    stTag: TagAt(X, Y, Shift);
    stShell..stSplit: SolidAt(X, Y);
  else
    Track;
    FDownX := X;
    FDownY := Y;
    FStarted := FStep.Clicks = 0;
    FTyped := '';
    Click;
    FStarted := FStarted and (FStep.Clicks > 0);
  end;
  Changed;
end;

procedure TSketchEditor.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if (FTool = stNone) or (FView.Dragging <> snNone) then Exit;
  FX := X;
  FY := Y;
  FShift := Shift;
  case FTool of
    stSelect, stLasso:
      begin
        if not FPressed then Exit;
        if (Abs(X - FDownX) > DragReach) or (Abs(Y - FDownY) > DragReach) then
          FBox := True;
        if FBox and (FTool = stLasso) then AddToLasso;
      end;
    stErase:
      if FPressed then EraseAt(X, Y);
    stPaint: Exit;
    stTag: TrackTag;
    stShell..stSplit: TrackSolid;
  else
    { Shift keeps the direction that the line or the section plane has now. }
    if not (ssShift in Shift) then
      FShiftLocked := False
    else if not FShiftLocked and (FTool in [stSection, stPlace]) and (FSnap.Kind <> skNone) then
    begin
      FShiftLocked := True;
      FShiftWay := FStep.Normal;
    end
    else if not FShiftLocked and (FTool in [stLine, stMove, stTape]) and
      (FStep.Clicks > 0) and
      (Length3(Sub3(FStep.Current, FStep.Points[0])) > SamePoint) then
    begin
      FShiftLocked := True;
      FShiftWay := Normalize3(Sub3(FStep.Current, FStep.Points[0]));
    end;
    Track;
  end;
  Changed;
end;

procedure TSketchEditor.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button <> mbLeft) or not FPressed then Exit;
  FPressed := False;
  FX := X;
  FY := Y;
  FShift := Shift;
  case FTool of
    stSelect, stLasso:
      if FBox then
      begin
        SelectBox;
        FBox := False;
      end;
    stErase:
      if FModel.Changing then
      begin
        FModel.EndChange;
        FDirty := True;
      end;
    stPaint, stTag, stShell..stSplit: ;
  else
    if (FTool in [stFreehand, stMirror]) and (FStep.Clicks > 0) then
    begin
      Track;
      Finish;
    end
    { Dragging does the same as two clicks. }
    else if FStarted and ((Abs(X - FDownX) > DragReach) or (Abs(Y - FDownY) > DragReach)) then
    begin
      Track;
      Click;
    end;
    FStarted := False;
  end;
  Changed;
end;

{ The keyboard }

function TSketchEditor.IsTyping: Boolean;
begin
  Result := FTyped <> '';
end;

function TSketchEditor.KeyPress(Key: Char): Boolean;
begin
  Result := False;
  { A dimension only tells what is there. }
  if not HasCameraValue and not (FTool in [stLine..stProtractor, stGrid..stStamp, stDetail,
    stTexture..stRotated, stMirror]) then Exit;
  Result := (Key in ['0'..'9', '.', ',', '-', '/', '*']) or
    ((FTyped <> '') and (Key in ['m', 'M', 'c', 'C', 's', 'S', 'x', 'X', ' ', '''', '"', 'f',
    'F', 't', 'T', 'i', 'I', 'n', 'N'])) or
    ((FTyped <> '') and HasCameraValue and (Key in ['d', 'D', 'e', 'E', 'g', 'G']));
  if not Result then Exit;
  FError := '';
  FTyped := FTyped + Key;
  Changed;
end;

function TSketchEditor.KeyDown(Key: Word; Shift: TShiftState): Boolean;
var
  Values: TTypedValues;
  Axis: Integer;
begin
  Result := True;
  case Key of
    vkEscape:
      if FTyped <> '' then
      begin
        FTyped := '';
        Changed;
      end
      else if (FTool in [stSelect, stLasso]) and not FBox and (FModel.NumOpen > 0) then
        ClosePart
      else
      begin
        if FTool in SolidTools then FModel.SelectNone;
        if FStep.Clicks = 0 then DropTexture;
        Cancel;
      end;
    vkBack:
      if FTyped <> '' then
      begin
        SetLength(FTyped, Length(FTyped) - 1);
        Changed;
      end
      else
        EraseSelected;
    vkDelete: EraseSelected;
    vkReturn:
      begin
        if (FTyped = '') and (FHeld.Face >= 0) then
        begin
          { It is done, as with a click beside the face. }
          if FStep.Clicks > 0 then
            Click
          else
          begin
            DropTexture;
            Changed;
          end;
          Exit;
        end;
        if FTyped = '' then Exit(False);
        if HasCameraValue then
        begin
          FError := '';
          if not TypeCamera(FTyped) then FError := '읽을 수 없는 치수입니다.';
        end
        else if ReadTyped(FTyped, FModel.Units, Values) then
        begin
          FTyped := '';
          FError := '';
          if FTool = stTexture then
            TypeTexture(Values)
          else if FStep.Clicks > 0 then
            ApplyTyped(Values)
          else
            Correct(Values);
        end
        else
          FError := '읽을 수 없는 치수입니다.';
        FTyped := '';
        Changed;
      end;
    vkUp, vkRight, vkLeft, vkDown:
      begin
        if (FTool in StillTools) or (FTool = stTexture) then Exit(False);
        Axis := 0;
        case Key of
          vkRight: Axis := 1;
          vkLeft: Axis := 2;
          vkUp: Axis := 3;
        end;
        if FLock = Axis then Axis := 0;
        FLock := Axis;
        if FTool = stMirror then
        begin
          FLock := 0;
          if (Key = vkDown) or (FStep.Clicks > 0) or not FModel.HasSelection then Exit;
          case Key of
            vkRight: Axis := 1;
            vkLeft: Axis := 2;
          else
            Axis := 3;
          end;
          FStep.Normal := AxisWays[Axis];
          FStep.Points[0] := FModel.SelectionBox.Center;
          FStep.Sizes[0] := 0;
          FStep.Clicks := 1;
          Finish;
          Changed;
          Exit;
        end;
        if (FLock > 0) and (FStep.Clicks = 1) and (FTool in [stRectangle, stCircle, stPolygon,
          stArc, stRotate, stProtractor, stCenterArc, stPie]) then
          FStep.Normal := AxisWays[FLock];
        Track;
        Changed;
      end;
    vkMenu, vkControl:
      begin
        if (FTool = stAxes) and (FStep.Clicks > 0) then
        begin
          Inc(FStep.Turns[FStep.Clicks - 1]);
          Changed;
          Exit;
        end;
        if FTool in [stTape, stProtractor] then
        begin
          FMakesGuides := not FMakesGuides;
          Changed;
          Exit;
        end;
        if not (FTool in [stMove, stFollow, stMirror]) then Exit(False);
        FStep.Copies := not FStep.Copies;
        if FStep.Clicks > 0 then Track;
        Changed;
      end;
    vkEqual, vkAdd, vkMinus, vkSubtract:
      begin
        if not (ssAlt in Shift) or not (FTool in ArcTools + [stCircle, stPolygon]) then
          Exit(False);
        Axis := 1;
        if Key in [vkMinus, vkSubtract] then Axis := -1;
        case FTool of
          stCircle: FSides := Max(3, FSides + Axis);
          stPolygon: FCorners := Max(3, FCorners + Axis);
        else
          FArcSides := Max(2, FArcSides + Axis);
        end;
        Changed;
      end;
  else
    Result := False;
  end;
end;

procedure TSketchEditor.ApplyTyped(const Values: TTypedValues);
var
  Way: TVector3;
  Value: Double;
begin
  Value := Values[0].Value;
  { Neither angles nor factors have a unit. }
  if (FTool in [stRotate, stProtractor, stScale]) or
    (FTool in [stCenterArc, stPie]) and (FStep.Clicks = 2) then Value := Values[0].Plain;
  if Values[0].Kind = tkSides then
  begin
    if (Value < 2) or (Value < 3) and not (FTool in ArcTools) or
      not (FTool in [stCircle, stPolygon] + ArcTools) then
    begin
      FError := '여기에서는 쓸 수 없는 값입니다.';
      Exit;
    end;
    if FTool in ArcTools then
      FArcSides := Round(Value)
    else if FTool = stCircle then
      FSides := Round(Value)
    else
      FCorners := Round(Value);
    Exit;
  end;
  if (Values[0].Kind in [tkCopies, tkParts]) or
    ((Length(Values) > 1) and not (FTool in [stRectangle, stGrid])) then
  begin
    FError := '여기에서는 쓸 수 없는 값입니다.';
    Exit;
  end;
  case FTool of
    stFollow:
      begin
        FError := '경로는 마우스로 정합니다.';
        Exit;
      end;
    stLine, stMove, stTape:
      begin
        Way := Sub3(FStep.Current, FStep.Points[0]);
        if ((FLock > 0) or FShiftLocked) and (Length3(FStep.Along) = 0) then
          if Dot3(Way, LockWay) < 0 then
            Way := Scale3(LockWay, -1)
          else
            Way := LockWay;
        if Length3(Way) <= SamePoint then
        begin
          { The mouse is still where the last line ended, and so that one is meant. }
          if (FTool = stLine) and FCanCorrect then
            Correct(Values)
          else
            FError := '먼저 마우스로 방향을 정하세요.';
          Exit;
        end;
        FStep.Current := Add3(FStep.Points[0], Scale3(Normalize3(Way), Value));
        FStep.Sizes[0] := Value;
      end;
    stGrid:
      if FStep.Clicks = 1 then
      begin
        FStep.Sizes[0] := Abs(Value);
        if Length(Values) = 1 then
        begin
          Click;
          Exit;
        end;
        FStep.Sizes[1] := Values[1].Value * IfThen(FStep.Sizes[1] < 0, -1, 1);
      end
      else
        FStep.Sizes[1] := Value * IfThen(FStep.Sizes[1] < 0, -1, 1);
    stRectangle:
      begin
        { The mouse says to which side. }
        if Values[0].Kind = tkLength then
          FStep.Sizes[0] := Value * IfThen(FStep.Sizes[0] < 0, -1, 1);
        if (Length(Values) > 1) and (Values[1].Kind = tkLength) then
          FStep.Sizes[1] := Values[1].Value * IfThen(FStep.Sizes[1] < 0, -1, 1);
      end;
    stFreehand, stPointArc, stCenterArc, stPie, stArc, stRotated:
      if FTool = stFreehand then
      begin
        FError := '선은 마우스로 그립니다.';
        Exit;
      end
      else if FStep.Clicks = 1 then
      begin
        Way := Normalize3(Sub3(FStep.Current, FStep.Points[0]));
        if Length3(Way) < 0.5 then
        begin
          FError := '먼저 마우스로 방향을 정하세요.';
          Exit;
        end;
        FStep.Current := Add3(FStep.Points[0], Scale3(Way, Value));
        FStep.Sizes[0] := Abs(Value);
        Click;
        Exit;
      end
      else if FTool = stPointArc then
      begin
        FError := '끝점은 마우스로 정합니다.';
        Exit;
      end
      else if FTool in [stCenterArc, stPie] then
      begin
        if (Value = 0) or (Abs(Value) > 360) then
        begin
          FError := '각도는 360°까지 넣을 수 있습니다.';
          Exit;
        end;
        FStep.Sizes[0] := DegToRad(Value) * IfThen(FStep.Sizes[0] < 0, -1, 1);
      end
      else if FTool = stRotated then
      begin
        if Length3(Sub3(FStep.Current, FStep.Points[1])) <= SamePoint then
        begin
          FError := '먼저 마우스로 방향을 정하세요.';
          Exit;
        end;
        if Value < 0 then
          FStep.Current := Sub3(Scale3(FStep.Points[1], 2), FStep.Current);
        FStep.Sizes[0] := Abs(Value);
      end
      else
        FStep.Sizes[0] := Value * IfThen(FStep.Sizes[0] < 0, -1, 1);
    stMirror: FStep.Sizes[0] := Value * IfThen(FStep.Sizes[0] < 0, -1, 1);
    stPushPull, stOffset, stLift, stStamp, stDetail:
      begin
        { Typed, it goes as far as wanted, also out of the other side of a body. }
        Value := Value * IfThen(FStep.Sizes[0] < 0, -1, 1);
        if FStep.OnlyOut and (Value < 0) then
        begin
          FError := '옆면과 뾰족하게 만나는 면은 안으로 밀 수 없습니다.';
          Exit;
        end;
        FStep.Sizes[0] := Value;
      end;
    stRotate, stProtractor:
      begin
        if FStep.Clicks < 2 then Exit;
        FStep.Sizes[0] := DegToRad(Value) * IfThen(FStep.Sizes[0] < 0, -1, 1);
      end;
    stScale:
      begin
        if Value <= 0 then
        begin
          FError := '배율은 0보다 커야 합니다.';
          Exit;
        end;
        FStep.Sizes[0] := Value;
      end;
    stCalibrate:
      begin
        if FStep.Clicks < 2 then
        begin
          FError := '먼저 길이를 아는 두 점을 누르세요.';
          Exit;
        end;
        if Value <= SamePoint then
        begin
          FError := '길이는 0보다 커야 합니다.';
          Exit;
        end;
        FStep.Sizes[1] := Value;
      end;
  else
    FStep.Sizes[0] := Abs(Value);
  end;
  Finish;
end;

{ A measurement that is typed after the last click changes what was just made. }
procedure TSketchEditor.Correct(const Values: TTypedValues);
var
  Number, I: Integer;
  Way: TVector3;
begin
  if FMeasured > 0 then
  begin
    ResizeModel(Values);
    Exit;
  end;
  if FTool in GroundTools then
  begin
    if (Values[0].Kind <> tkLength) or (Length(Values) > 1) or (Values[0].Value < 1) then
    begin
      FError := '여기에서는 쓸 수 없는 값입니다.';
      Exit;
    end;
    case FTool of
      stGrid: FGridStep := Values[0].Value;
      stLift: FReach := Values[0].Value;
      stStamp: FMargin := Values[0].Value;
    end;
    Exit;
  end;
  if (Values[0].Kind = tkSides) and not FCanCorrect then
  begin
    ApplyTyped(Values);
    Exit;
  end;
  if not FCanCorrect or not FModel.CanUndo then
  begin
    FError := '치수를 넣을 대상이 없습니다.';
    Exit;
  end;
  if (Values[0].Kind in [tkCopies, tkParts]) and ((FTool <> stMove) or not FLast.Copies) then
  begin
    FError := '이동으로 복사한 뒤에만 쓸 수 있습니다.';
    Exit;
  end;
  FModel.Undo;
  FStep := FLast;
  if Values[0].Kind in [tkCopies, tkParts] then
  begin
    Number := Round(Values[0].Value);
    Way := Sub3(FStep.Current, FStep.Points[0]);
    if Values[0].Kind = tkParts then
      Way := Scale3(Way, 1 / Number);
    FModel.BeginChange;
    { Each copy is selected, and so becomes the source of the next one. }
    for I := 1 to Number do
      FModel.CopySelected(Way);
    FModel.EndChange;
    if FStep.Alone then
      FModel.MarkPicked;
    Cancel;
    FCanCorrect := True;
    Exit;
  end;
  if FTool in LiveTools then
    FModel.BeginChange;
  { Back to where the camera was before the size changed }
  if FTool = stCalibrate then
    FollowScale(FStep.Points[0], FStep.Sizes[0] / FStep.Sizes[1]);
  ApplyTyped(Values);
  if Values[0].Kind = tkSides then
    Finish;
  if FError <> '' then
  begin
    { It stays as it was. }
    if FModel.Changing then
      FModel.CancelChange;
    if FTool = stCalibrate then
      FollowScale(FLast.Points[0], FLast.Sizes[1] / FLast.Sizes[0]);
    FStep := Default(TToolStep);
    FStep.Face := -1;
    FModel.Redo;
    FCanCorrect := True;
  end;
end;

{ Texts }

function TSketchEditor.HasCameraValue: Boolean;
begin
  Result := (FTool = stNone) and (FView.Navigation in [snZoom, snLook, snWalk, snStand]);
end;

{ Degrees, or with mm the focal length of a lens }
function TSketchEditor.TypeCamera(Text: string): Boolean;
var
  Values: TTypedValues;
  Lens: Boolean;
  Value: Double;
begin
  Text := LowerCase(Trim(Text));
  if FView.Navigation = snZoom then
  begin
    Lens := EndsStr('mm', Text);
    if Lens then SetLength(Text, Length(Text) - 2);
    if EndsStr('deg', Text) then SetLength(Text, Length(Text) - 3);
    Result := TryStrToFloat(Trim(Text), Value, TFormatSettings.Invariant) and (Value > 0);
    if not Result then Exit;
    if Lens then Value := RadToDeg(2 * ArcTan(FilmSize / 2 / Value));
    FView.FieldOfView := Value;
    Exit;
  end;
  Result := ReadTyped(Text, FModel.Units, Values) and (Length(Values) = 1) and
    (Values[0].Kind = tkLength) and (Values[0].Value > 0);
  if Result then FView.EyeHeight := Values[0].Value;
end;

function TSketchEditor.GetMeasureName: string;
begin
  Result := '치수';
  case FTool of
    stNone:
      if FView.Navigation = snZoom then Result := '시야각'
      else if HasCameraValue then Result := '눈높이';
    stLine, stMove, stTape, stSize: Result := '길이';
    stCalibrate: Result := '실제 길이';
    stArc: if FStep.Clicks = 2 then Result := '돌출' else Result := '길이';
    stRectangle: Result := '치수';
    stCircle, stPolygon:
      if FStep.Clicks = 0 then Result := '변' else Result := '반경';
    stPushPull, stOffset, stMirror: Result := '거리';
    stRotate, stProtractor: Result := '각도';
    stCenterArc, stPie:
      if FStep.Clicks = 0 then Result := '변'
      else if FStep.Clicks = 1 then Result := '반경'
      else Result := '각도';
    stPointArc: if FStep.Clicks = 0 then Result := '변' else Result := '길이';
    stRotated: if FStep.Clicks = 2 then Result := '너비' else Result := '길이';
    stScale: Result := '배율';
    stTexture:
      if FStep.Clicks = 0 then Result := '무늬 크기'
      else if FHeld.Pin <= Ord(tpMove) then Result := '거리'
      else if FHeld.Pin = Ord(tpTurn) then Result := '각도'
      else Result := '무늬 크기';
    stGrid:
      case FStep.Clicks of
        0: Result := '눈금';
        1: Result := '길이';
      else
        Result := '너비';
      end;
    stDetail: if FStep.Clicks > 0 then Result := '높이';
    stLift: if FStep.Clicks = 0 then Result := '반경' else Result := '높이';
    stStamp: if FStep.Clicks = 0 then Result := '비탈' else Result := '높이';
  end;
end;

function TSketchEditor.GetMeasure: string;
begin
  if FTyped <> '' then Exit(FTyped);
  if FTool = stTexture then Exit(GetTextureMeasure);
  Result := '';
  if HasCameraValue then
  begin
    if FView.Navigation = snZoom then Exit(NumberText(FView.FieldOfView, 1) + '°');
    Exit(LengthText(FView.EyeHeight, FModel.Units));
  end;
  if FStep.Clicks = 0 then
  begin
    if FTool = stCircle then Result := IntToStr(FSides);
    if FTool = stPolygon then Result := IntToStr(FCorners);
    if FTool in ArcTools then Result := IntToStr(FArcSides);
    case FTool of
      stGrid: Result := LengthText(FGridStep, FModel.Units);
      stLift: Result := LengthText(FReach, FModel.Units);
      stStamp: Result := LengthText(FMargin, FModel.Units);
    end;
    if FMeasured > 0 then Result := LengthText(FMeasured, FModel.Units);
    if FCanCorrect and (FTool = stTape) then
      Result := LengthText(FLast.Sizes[0], FModel.Units);
    if FCanCorrect and (FTool = stProtractor) then
      Result := AngleText(RadToDeg(FLast.Sizes[0]), FModel.Units);
    Exit;
  end;
  case FTool of
    stRectangle: Result := LengthText(Abs(FStep.Sizes[0]), FModel.Units) + ', ' +
      LengthText(Abs(FStep.Sizes[1]), FModel.Units);
    stLabel, stAxes: ;
    stSize:
      if FStep.Clicks = 1 then
        Result := LengthText(FStep.Sizes[0], FModel.Units)
      else
        Result := LengthText(SizeValue(FStep.Size), FModel.Units);
    stFreehand: ;
    stCenterArc, stPie:
      if FStep.Clicks = 2 then
        Result := AngleText(RadToDeg(Abs(FStep.Sizes[0])), FModel.Units)
      else
        Result := LengthText(FStep.Sizes[0], FModel.Units);
    stRotate, stProtractor:
      if FStep.Clicks = 2 then Result := AngleText(RadToDeg(FStep.Sizes[0]), FModel.Units);
    stScale: Result := NumberText(FStep.Sizes[0], 2);
    stPushPull, stOffset, stLift, stStamp, stDetail:
      Result := LengthText(FStep.Sizes[0], FModel.Units);
    stGrid: Result := LengthText(Abs(FStep.Sizes[FStep.Clicks - 1]), FModel.Units);
  else
    Result := LengthText(Abs(FStep.Sizes[0]), FModel.Units);
  end;
end;

function TSketchEditor.GetHint: string;
const
  Snaps: array[TSnapKind] of string = ('', '원점', '끝점', '중간점', '중심', '모서리에서',
    '빨간색 축에서', '녹색 축에서', '파란색 축에서', '방향 고정', '면에서', '도면에서', '', '교차점', '안내선에서', '안내점');
  AxisTitles: array[1..3] of string = ('빨간색 축', '녹색 축', '파란색 축');
var
  First: Boolean;
begin
  if FError <> '' then Exit(FError);
  First := FStep.Clicks = 0;
  case FTool of
    stNone:
      case FView.Navigation of
        snOrbit: Result := '끌어서 화면을 돌립니다. Shift = 이동, Option = 기울이기, ' +
          '두 번 누르기 = 그 점을 가운데로';
        snPan: Result := '끌어서 화면을 옮깁니다.';
        snZoom: Result := '위로 끌면 확대, 아래로 끌면 축소됩니다. Shift = 시야각. ' +
          '35deg나 50mm처럼 입력해도 됩니다.';
        snWindow: Result := '크게 볼 곳을 상자로 끌어서 정하세요.';
        snLook: Result := '끌어서 둘러봅니다. 눈높이를 입력할 수 있습니다.';
        snWalk: Result := '끌어서 걷습니다. 멀리 끌수록 빠릅니다. Shift = 위아래와 옆으로, ' +
          'Option = 뛰기, Command = 벽 지나가기';
        snStand: Result := '설 곳을 누르세요. 누른 채 볼 곳까지 끌 수도 있습니다.';
      end;
    stSelect, stLasso:
      if FModel.NumOpen > 0 then
        Result := '그룹이나 컴포넌트 안을 고치고 있습니다. 바깥을 누르거나 Esc를 누르면 나갑니다.'
      else if FTool = stLasso then
        Result := '선택할 것의 둘레를 따라 끕니다. 시계 방향 = 걸친 것까지, 반대 방향 = 모두 들어온 것만'
      else Result := '눌러서 선택하거나 끌어서 여러 개를 선택합니다. Shift = 추가/제거, ' +
      'Option = 추가, Shift+Option = 제거';
    stErase: Result := '지울 모서리를 누르거나 그 위로 끕니다.';
    stPaint: Result := '칠할 면을 누르세요. Command = 재질 가져오기, Shift = 같은 재질 모두, ' +
      'Option = 이어진 면만';
    stTag:
      begin
        if Tag > 0 then
          Result := Format('"%s" 태그를 붙일 것을 누르세요.', [FModel.Tags[Tag].Name])
        else
          Result := '태그를 뗄 것을 누르세요. 붙일 태그는 태그 창에서 고릅니다.';
        Result := Result + ' Command = 태그 가져오기, Shift = 같은 태그 모두 바꾸기, ' +
          'Option = 같은 컴포넌트 모두';
        if InRange(FTagUnder, 1, FModel.NumTags) then
          Result := Format('지금 태그: %s  |  ', [FModel.Tags[FTagUnder].Name]) + Result
        else if FTagUnder = 0 then
          Result := '지금 태그: 없음  |  ' + Result;
      end;
    stLine:
      if First then Result := '시작점을 누르세요.'
      else Result := '끝점을 누르거나 길이를 입력하세요. 화살표 키 = 축 고정, Esc = 그만';
    stArc:
      if First then Result := '호의 시작점을 누르세요.'
      else if FStep.Clicks = 1 then Result := '호의 끝점을 누르거나 길이를 입력하세요.'
      else Result := '돌출 거리를 누르거나 입력하세요.';
    stCenterArc, stPie:
      if First then Result := '중심점을 누르세요. 화살표 키 = 그릴 면의 방향, 숫자와 s = 변의 수'
      else if FStep.Clicks = 1 then Result := '호가 시작할 곳을 누르거나 반경을 입력하세요.'
      else Result := '호가 끝날 곳을 누르거나 각도를 입력하세요.';
    stPointArc:
      if First then Result := '호의 시작점을 누르세요.'
      else if FStep.Clicks = 1 then Result := '호가 지나갈 점을 누르세요.'
      else Result := '호의 끝점을 누르세요.';
    stRotated:
      if First then Result := '첫 번째 모퉁이를 누르세요.'
      else if FStep.Clicks = 1 then Result := '첫 변의 끝을 누르거나 길이를 입력하세요. 화살표 키 = 축 고정'
      else Result := '직사각형이 설 쪽을 누르거나 너비를 입력하세요.';
    stAxes:
      if FModel.NumOpen > 0 then Result := '그룹이나 컴포넌트 밖에서 축을 옮길 수 있습니다.'
      else if First then Result := '축의 원점이 될 곳을 누르세요.'
      else if FStep.Clicks = 1 then
        Result := AxisTitles[AxisOf(1)] + '이 갈 쪽을 누르세요. 같은 곳을 다시 누르면 방향은 ' +
          '그대로입니다. Option = 다른 축'
      else Result := AxisTitles[AxisOf(2)] + '이 갈 쪽을 누르세요. Option = 다른 축';
    stFreehand: Result := '누른 채로 끌어서 그립니다. 시작한 곳에서 놓으면 면이 됩니다.';
    stMirror:
      if not FModel.HasSelection then Result := '뒤집을 것을 누르세요.'
      else Result := '뒤집을 평면을 누르거나 끌어서 옮기세요. 화살표 키 = 빨강, 초록, 파랑 축으로 뒤집기, ' +
        'Option = 복사';
    stRectangle:
      if First then Result := '첫 번째 모퉁이를 누르세요. 화살표 키 = 그릴 면의 방향'
      else Result := '반대쪽 모퉁이를 누르거나 가로,세로를 입력하세요.';
    stCircle, stPolygon:
      if First then Result := '중심점을 누르세요. 숫자와 s = 변의 수 (예: 12s)'
      else Result := '반경을 누르거나 입력하세요.';
    stPushPull:
      if First then Result := '밀거나 끌 면을 고르세요. 두 번 누르기 = 지난번과 같은 거리'
      else Result := '거리를 누르거나 입력하세요.';
    stMove:
      if First then Result := '옮길 기준점을 누르세요. Option = 복사'
      else if (FStep.Grips = nil) and (FStep.Ways in [1, 2]) and not FStep.Copies and
        (FLock = 0) then
        Result := '옮길 곳을 누르거나 거리를 입력하세요. 화살표 키 = 면을 접으면서 축을 따라 옮기기, ' +
          'Option = 복사'
      else Result := '옮길 곳을 누르거나 거리를 입력하세요. 화살표 키 = 축 고정, Option = 복사';
    stRotate:
      if First then Result := '회전의 중심을 누르세요. 화살표 키 = 회전축'
      else if FStep.Clicks = 1 then Result := '회전을 시작할 방향을 누르세요.'
      else Result := '회전할 각도를 누르거나 입력하세요.';
    stScale:
      if not FModel.HasSelection then Result := '크기를 바꿀 면을 고르세요.'
      else if First then Result := '조절점을 누르세요.'
      else Result := '조절점을 옮기거나 배율을 입력하세요.';
    stOffset:
      if First and (OnlySelectedFace < 0) and FModel.HasSelection then
        Result := '오프셋할 면을 누르세요. 한 평면에 이어진 모서리를 골라 두었으면 그 선을 오프셋합니다.'
      else if First then Result := '오프셋할 면을 누르세요. 이어진 모서리는 먼저 골라 둡니다.'
      else Result := '거리를 누르거나 입력하세요.';
    stCalibrate:
      if FCanCorrect then Result := '도면의 축척을 맞추었습니다.'
      else if First then Result := '도면에서 실제 길이를 아는 두 점 가운데 첫 번째를 누르세요.'
      else if FStep.Clicks = 1 then Result := '두 번째 점을 누르세요. 멀리 떨어진 두 점일수록 정확합니다.'
      else Result := '두 점 사이의 실제 길이를 입력하고 Return을 누르세요 (예: 3600, 3.6m).';
    stTape:
      if FMeasured > 0 then
        Result := '실제 길이를 입력하고 Return을 누르면 모델 전체의 크기가 그 비율로 바뀝니다.'
      else if not First then Result := '잴 곳을 누르거나 길이를 입력하세요. 화살표 키 = 축 고정'
      else if FMakesGuides then Result := '잴 곳을 누르세요. 모서리 = 평행한 안내선, ' +
        '끝점 = 안내점. Option = 안내선 없이 재기'
      else Result := '잴 곳을 누르세요. Option = 안내선도 만들기';
    stProtractor:
      if First then Result := '각도의 꼭짓점을 누르세요. 화살표 키 = 잴 면의 방향, ' +
        'Option = 안내선 만들기 켜기/끄기'
      else if FStep.Clicks = 1 then Result := '각도를 재기 시작할 방향을 누르세요.'
      else Result := '잴 방향을 누르거나 각도를 입력하세요.';
    stFollow:
      if FBlocked then Result := '이 면은 그 경로를 따라갈 수 없습니다.'
      else if not First then
        if FStep.Copies then Result := '둘레를 따라갈 면을 누르세요. Option = 모서리 따라가기'
        else Result := '경로가 되는 모서리 위로 옮긴 뒤 끝에서 누르세요. Option = 면의 둘레 따라가기'
      else if FModel.HasSelection then Result := '고른 경로를 따라갈 면을 누르세요.'
      else Result := '경로를 따라갈 면을 누르세요. 모서리나 면을 먼저 골라 두면 그것이 경로가 됩니다.';
    stAlong:
      if FBlocked then
        Result := Format('이 경로에는 놓을 수 없거나 복사본이 %d개보다 많아집니다.', [MaxAlong])
      else if First then Result := '경로를 따라 복사할 그룹이나 컴포넌트를 누르세요.'
      else Result := '경로가 되는 모서리 위로 옮긴 뒤 누르세요. 간격은 만든 다음 바꿀 수 있습니다.';
    stShell..stSplit: Result := GetSolidHint;
    stPlace:
      if FLoose.IsClip then Result := '붙여넣을 곳을 누르세요. Esc = 취소'
      else Result := '놓을 곳을 누르세요. 화살표 키 = 축에 맞추기, Shift = 방향 고정, Esc = 취소';
    stGrid:
      if First then Result := '격자의 첫 번째 모퉁이를 누르세요. 숫자 = 눈금 간격'
      else if FStep.Clicks = 1 then
        Result := '첫 변의 끝을 누르거나 길이를 입력하세요. 가로,세로를 한꺼번에 입력해도 됩니다.'
      else Result := '격자가 놓일 쪽을 누르거나 너비를 입력하세요.';
    stLift:
      if First then Result := '솟게 하거나 팔 곳의 가운데를 누르세요. 골라 둔 면과 모서리가 있으면 ' +
        '그 둘레가 함께 움직입니다. 숫자 = 반경'
      else Result := '위나 아래로 옮긴 뒤 누르거나 높이를 입력하세요.';
    stStamp:
      if FBlocked then
        Result := '자리가 지형 밖으로 나갑니다. 비탈의 너비를 줄이거나 지형 안쪽에 놓으세요.'
      else if not First then
        Result := '위나 아래로 옮긴 뒤 누르거나, 누른 곳에서 잰 높이를 입력하세요.'
      else if FPads = nil then
        Result := '지형 위에 세울 건물을 누르세요. 숫자 = 둘레 비탈의 너비'
      else Result := '자리를 다질 지형을 누르세요. 숫자 = 둘레 비탈의 너비';
    stDrape:
      if FModel.HasSelection then Result := '고른 선을 입힐 지형을 누르세요.'
      else Result := '지형에 입힐 선이나 면, 그룹을 누르세요. 여러 개는 먼저 골라 둡니다.';
    stDetail:
      if not First then Result := '점을 위나 아래로 옮긴 뒤 누르거나 높이를 입력하세요.'
      else if FModel.HasSelection then Result := '골라 둔 지형이나 면을 누르면 삼각형을 잘게 나눕니다.'
      else Result := '지형에 점을 더할 곳을 누르세요. 지형이나 면을 골라 두면 삼각형을 잘게 나눕니다.';
    stFlip: Result := '방향을 바꿀 삼각형의 모서리를 누르세요.';
    stTexture: Result := GetTextureHint;
    stSection: Result := '자를 곳을 누르세요. 화살표 키 = 축에 맞추기, Shift = 방향 고정';
    stLabel:
      if First then Result := '설명할 곳을 누르세요. 두 번 누르면 선 없이, 빈 곳을 누르면 화면에 씁니다.'
      else Result := '문자를 둘 곳을 누르세요.';
    stSize:
      if First then Result := '모서리나 원을 누르세요. 두 점 사이는 첫 번째 점부터 누릅니다.'
      else if FStep.Clicks = 1 then Result := '두 번째 점을 누르세요.'
      else Result := '치수를 둘 곳을 누르세요. 화살표 키 = 축 고정';
  else
    Result := '';
  end;
  if FCanCorrect and (FTool = stMove) and FLast.Copies then
    Result := '숫자와 x = 그만큼 더 복사 (예: 3x), /와 숫자 = 사이를 나누어 복사 (예: /3)'
  else if FCanCorrect then
  begin
    if Result[Length(Result)] <> '.' then
      Result := Result + '.';
    Result := Result + ' 치수를 다시 입력해서 고칠 수도 있습니다.';
  end;
  if (FTool in [stLine..stFollow, stSection, stPlace, stTexture..stRotated, stAxes]) and (Snaps[FSnap.Kind] <> '') then
    Result := Snaps[FSnap.Kind] + '  |  ' + Result;
{$ifdef WINDOWS}
  { The names of the keys there }
  Result := StringReplace(Result, 'Option', 'Alt', [rfReplaceAll]);
  Result := StringReplace(Result, 'Command', 'Ctrl', [rfReplaceAll]);
{$endif}
end;

{ Drawing }

{ Keeps what is on the graphics card as long as possible, because a scanned plan is large }
procedure TSketchEditor.BuildDrawings;
var
  I, J, Found: Integer;
  D: TSketchDrawing;
  Bitmap: TBitmap;

  function IsSame(const A, B: TVector3): Boolean;
  begin
    Result := (A.X = B.X) and (A.Y = B.Y) and (A.Z = B.Z);
  end;

begin
  for I := 0 to High(FShown) do
    FShown[I].Used := False;
  for I := 0 to FModel.NumDrawings - 1 do
  begin
    D := FModel.Drawings[I];
    Found := -1;
    for J := 0 to High(FShown) do
      if not FShown[J].Used and (FShown[J].Source.Image = D.Image) and
        (FShown[J].Source.Lines = D.Lines) then
      begin
        Found := J;
        { One that is at its place already is the best. }
        if IsSame(FShown[J].Source.Origin, D.Origin) and
          IsSame(FShown[J].Source.Across, D.Across) and IsSame(FShown[J].Source.Up, D.Up) then
          Break;
      end;
    if Found < 0 then
    begin
      Found := Length(FShown);
      SetLength(FShown, Found + 1);
      if D.Image <> nil then
      begin
        FShown[Found].Picture := TScenePicture.Create;
        try
          Bitmap := DecodeImage(D.Image);
          FShown[Found].Picture.SetBitmap(Bitmap);
          Bitmap.Free;
        except
          { A damaged file leaves the place empty. }
          on ESketchError do;
        end;
      end
      else
      begin
        FShown[Found].Lines := TSceneLines.Create;
        FShown[Found].Texts := TSceneText.Create;
        FShown[Found].Texts.FontName := PlanFont;
      end;
    end
    else if IsSame(FShown[Found].Source.Origin, D.Origin) and
      IsSame(FShown[Found].Source.Across, D.Across) and IsSame(FShown[Found].Source.Up, D.Up) then
    begin
      FShown[Found].Used := True;
      FShown[Found].Source := D;
      Continue;
    end;
    FShown[Found].Used := True;
    FShown[Found].Source := D;
    if D.Image <> nil then
      FShown[Found].Picture.SetCorners(D.Origin, DrawingPoint(D, D.Width, 0),
        DrawingPoint(D, 0, D.Height))
    else
    begin
      FShown[Found].Lines.Clear;
      FShown[Found].Lines.SetOrigin(D.Origin);
      for J := 0 to High(D.Lines) do
        FShown[Found].Lines.AddLine(DrawingPoint(D, D.Lines[J].X1, D.Lines[J].Y1),
          DrawingPoint(D, D.Lines[J].X2, D.Lines[J].Y2), PlanColor, 1.1);
      FShown[Found].Texts.Clear;
      FShown[Found].Texts.SetOrigin(D.Origin);
      ShowTexts(D, FShown[Found].Texts, PlanColor);
    end;
  end;
  { What undo can bring back is made anew then. }
  Found := 0;
  for I := 0 to High(FShown) do
    if FShown[I].Used then
    begin
      if Found < I then FShown[Found] := FShown[I];
      Inc(Found);
    end
    else
    begin
      FShown[I].Picture.Free;
      FShown[I].Lines.Free;
      FShown[I].Texts.Free;
    end;
  SetLength(FShown, Found);
end;

procedure TSketchEditor.Build;
var
  I, J, Hover: Integer;
  Drawing: TSketchDrawing;
  Corners: array[0..3] of TVector3;
begin
  BuildDrawings;
  Hover := FHover;
  if FModel.Changing then Hover := -1;
  FShow.Style := FModel.Style;
  FShow.Build(Hover);
  FFrames.Clear;
  for I := 0 to FModel.NumDrawings - 1 do
  begin
    Drawing := FModel.Drawings[I];
    if Drawing.Hidden or not Drawing.Selected then Continue;
    Corners[0] := Drawing.Origin;
    Corners[1] := DrawingPoint(Drawing, Drawing.Width, 0);
    Corners[2] := DrawingPoint(Drawing, Drawing.Width, Drawing.Height);
    Corners[3] := DrawingPoint(Drawing, 0, Drawing.Height);
    for J := 0 to 3 do
      FFrames.AddLine(Corners[J], Corners[(J + 1) and 3], PickedEdge, 2.6);
  end;
  FShownNotes := FModel.ShownNotes;
  FBuilt := FModel.Revision;
  FBuiltHover := Hover;
  FDirty := False;
end;

procedure TSketchEditor.BuildGuide(Painter: TScenePainter);
const
  Colors: array[TSnapKind] of TColor = ($00000000, $00303030, $0028A028, $00C8A000, $00A050A0,
    $002828C8, $002828C8, $0028A028, $00C83C28, $00A030C0, $00C87828, $00A07850, $00000000,
    $002828C8, $00504840, $00303030);
var
  Camera: TCamera3D;
  Path: TVectors;
  I: Integer;
  Color: TColor;
  Box: TBox3;
  Half: TVector3;

  { A square that always has the same size in the picture }
  procedure Square(const P: TVector3; Pixels: Double; C: TColor);
  var
    U, V, O: TVector3;
  begin
    U := Scale3(Camera.Right, Camera.UnitsPerPixel(P) * Pixels);
    V := Scale3(Camera.Up, Camera.UnitsPerPixel(P) * Pixels);
    O := Sub3(Sub3(P, U), V);
    U := Scale3(U, 2);
    V := Scale3(V, 2);
    FTop.AddLine(O, Add3(O, U), C, 2);
    FTop.AddLine(Add3(O, U), Add3(Add3(O, U), V), C, 2);
    FTop.AddLine(Add3(Add3(O, U), V), Add3(O, V), C, 2);
    FTop.AddLine(Add3(O, V), O, C, 2);
  end;

  { The outline of the face, one copy of its picture, and what holds it }
  procedure Pins;
  const
    Colors: array[TTexturePin] of TColor = ($002828C8, $0028A028, $00C83C28, $0000B4E6);
  var
    J: Integer;
    Pin: TTexturePin;
    Loop: TVectors;
  begin
    if FStep.Clicks = 0 then FreshTexture;
    if FHeld.Face < 0 then Exit;
    Loop := FHeld.Outline;
    for J := 0 to High(Loop) do
      FTop.AddLine(Loop[J], Loop[(J + 1) mod Length(Loop)], PickedEdge, 2);
    with FHeld do
    begin
      FTop.AddLine(Pins.Points[tpMove], Pins.Points[tpTurn], InkColor, 1.2, lpDashed);
      FTop.AddLine(Pins.Points[tpTurn], Pins.Points[tpDistort], InkColor, 1.2, lpDashed);
      FTop.AddLine(Pins.Points[tpDistort], Pins.Points[tpStretch], InkColor, 1.2, lpDashed);
      FTop.AddLine(Pins.Points[tpStretch], Pins.Points[tpMove], InkColor, 1.2, lpDashed);
    end;
    for Pin := High(TTexturePin) downto Low(TTexturePin) do
    begin
      Square(FHeld.Pins.Points[Pin], 5, Colors[Pin]);
      Square(FHeld.Pins.Points[Pin], 3, Colors[Pin]);
      Square(FHeld.Pins.Points[Pin], 1, Colors[Pin]);
      if FHeld.Pin = Ord(Pin) then
        Square(FHeld.Pins.Points[Pin], 8, InkColor);
    end;
  end;

  { The planes that the selection can be turned over at. The one under the mouse stands out. }
  procedure Mirrors;
  var
    K, L: Integer;
    Sheet: TVectors;
    Width: Single;
  begin
    FSheets.SetOrigin(Camera.Target);
    for K := 1 to 3 do
    begin
      if (FStep.Clicks > 0) and (Dot3(AxisWays[K], FStep.Normal) < 0.5) then Continue;
      Sheet := MirrorPlane(K);
      FSheets.AddTriangle(Sheet[0], Sheet[1], Sheet[2], AxisColors[K]);
      FSheets.AddTriangle(Sheet[0], Sheet[2], Sheet[3], AxisColors[K]);
      Width := 1.2;
      if (FStep.Face = K) or (FStep.Clicks > 0) then Width := 3;
      for L := 0 to 3 do
        FTop.AddLine(Sheet[L], Sheet[(L + 1) and 3], AxisColors[K], Width);
    end;
  end;

  procedure ShowGuide(const Guide: TSketchGuide);
  var
    A, B: TVector3;
  begin
    if GuideEnds(Camera, Guide, A, B) then
      FGuide.AddLine(A, B, $00504840, 1.2, lpDashed);
  end;

  procedure Show(const P: TVectors; Closed: Boolean);
  var
    K: Integer;
  begin
    for K := 1 to High(P) do
      FGuide.AddLine(P[K - 1], P[K], InkColor, 1.3);
    if Closed then
      FGuide.AddLine(P[High(P)], P[0], InkColor, 1.3);
  end;

  procedure Frame(X1, Y1, X2, Y2: Double; Pattern: TLinePattern);
  begin
    FTop.AddLine(Camera.OnGlass(X1, Y1), Camera.OnGlass(X2, Y1), InkColor, 1, Pattern);
    FTop.AddLine(Camera.OnGlass(X2, Y1), Camera.OnGlass(X2, Y2), InkColor, 1, Pattern);
    FTop.AddLine(Camera.OnGlass(X2, Y2), Camera.OnGlass(X1, Y2), InkColor, 1, Pattern);
    FTop.AddLine(Camera.OnGlass(X1, Y2), Camera.OnGlass(X1, Y1), InkColor, 1, Pattern);
  end;

  procedure NewAxes;
  var
    Place: TPlace3;
    Size: Double;
  begin
    Place := AxesHere;
    Size := Camera.UnitsPerPixel(Place.Origin) * 80;
    FTop.AddLine(Place.Origin, Add3(Place.Origin, Scale3(Place.X, Size)), AxisColors[1], 2);
    FTop.AddLine(Place.Origin, Add3(Place.Origin, Scale3(Place.Y, Size)), AxisColors[2], 2);
    FTop.AddLine(Place.Origin, Add3(Place.Origin, Scale3(Place.Z, Size)), AxisColors[3], 2);
    if FStep.Clicks > 0 then
      FTop.AddLine(Place.Origin, FStep.Current, AxisColors[AxisOf(FStep.Clicks)], 1,
        lpDashed);
  end;

  procedure Protractor;
  var
    U, V, P, Before: TVector3;
    K: Integer;
    Size: Double;
    Shade: TColor;
  begin
    PlaneAxes(FStep.Normal, FModel.Axes, U, V);
    P := FStep.Current;
    if FStep.Clicks > 0 then P := FStep.Points[0];
    Shade := InkColor;
    for K := 1 to 3 do
      if Length3(Cross3(AxisWays[K], FStep.Normal)) < 1e-6 then Shade := AxisColors[K];
    Size := Camera.UnitsPerPixel(P) * 60;
    Before := Add3(P, Scale3(U, Size));
    for K := 1 to 48 do
    begin
      Path[0] := Add3(P, Add3(Scale3(U, Size * Cos(K * Pi / 24)), Scale3(V,
        Size * Sin(K * Pi / 24))));
      FTop.AddLine(Before, Path[0], Shade, 1.5);
      Before := Path[0];
    end;
    if FStep.Clicks > 0 then
      FTop.AddLine(P, FStep.Current, Shade, 1, lpDashed);
    if FStep.Clicks > 1 then
      FTop.AddLine(P, FStep.Points[1], Shade, 1, lpDashed);
  end;

begin
  Camera := Painter.Camera;
  FGuide.Clear;
  FTop.Clear;
  if FBox and (FTool = stLasso) then
  begin
    for I := 0 to High(FLasso) do
      with FLasso[(I + 1) mod Length(FLasso)] do
        if OnlyWhole then
          FTop.AddLine(Camera.OnGlass(FLasso[I].X, FLasso[I].Y), Camera.OnGlass(X, Y), InkColor, 1)
        else
          FTop.AddLine(Camera.OnGlass(FLasso[I].X, FLasso[I].Y), Camera.OnGlass(X, Y), InkColor, 1,
            lpDashed);
    Exit;
  end;
  if FBox then
  begin
    if FX >= FDownX then
      Frame(FDownX, FDownY, FX, FY, lpSolid)
    else
      Frame(FDownX, FDownY, FX, FY, lpDashed);
    Exit;
  end;
  if FTool in [stNone, stSelect, stErase, stLasso] then Exit;
  Path := nil;
  SetLength(Path, 1);
  if FStep.Clicks > 0 then
  begin
    case FTool of
      stLine, stMove:
        begin
          Color := InkColor;
          for I := 1 to 3 do
            if (Length3(Sub3(FStep.Current, FStep.Points[0])) > SamePoint) and
              (Length3(Cross3(Normalize3(Sub3(FStep.Current, FStep.Points[0])),
              AxisWays[I])) < 1e-6) then Color := AxisColors[I];
          if FSnap.IsLevel then
            FGuide.AddLine(FSnap.Level, FStep.Current, InkColor, 1, lpDashed);
          if FShiftLocked or (FLock > 0) then
            FGuide.AddLine(FStep.Points[0], FStep.Current, Color, 3)
          else if FTool = stLine then
            FGuide.AddLine(FStep.Points[0], FStep.Current, Color, 1.6)
          else
            FGuide.AddLine(FStep.Points[0], FStep.Current, Color, 1.4, lpDashed);
        end;
      stTape:
        begin
          Color := InkColor;
          for I := 1 to 3 do
            if (FStep.Sizes[0] > SamePoint) and
              (Length3(Cross3(Sub3(FStep.Current, FStep.Points[0]), AxisWays[I])) <
              FStep.Sizes[0] * 1e-6) then Color := AxisColors[I];
          FTop.AddLine(FStep.Points[0], FStep.Current, Color, 1.8);
          if FMakesGuides and (Length3(FStep.Along) > 0) and Changes then
            ShowGuide(NewGuideHere);
        end;
      stProtractor:
        if (FStep.Clicks = 2) and FMakesGuides then
          ShowGuide(NewGuideHere);
      stSize:
        if FStep.Clicks = 1 then
          FTop.AddLine(FStep.Points[0], FStep.Current, InkColor, 1.1);
      stFollow, stAlong:
        begin
          for I := 1 to High(FPath.Points) do
            FTop.AddLine(FPath.Points[I - 1], FPath.Points[I], PathColor, 2.4);
          if FPath.Closed then
            FTop.AddLine(FPath.Points[High(FPath.Points)], FPath.Points[0], PathColor, 2.4);
        end;
      stCalibrate:
        FTop.AddLine(FStep.Points[0], FStep.Current, PickedEdge, 2);
      stRectangle: Show(RectanglePath, True);
      stCircle: Show(CirclePath(FSides), True);
      stPolygon: Show(CirclePath(FCorners), True);
      stArc:
        if FStep.Clicks = 1 then
          FGuide.AddLine(FStep.Points[0], FStep.Current, InkColor, 1.3)
        else
          Show(ArcPath, False);
    end;
  end;
  if (FTool in [stCenterArc, stPie, stPointArc, stRotated]) and (FStep.Clicks = 1) then
    FGuide.AddLine(FStep.Points[0], FStep.Current, InkColor, 1.3)
  else if FStep.Clicks > 0 then
    case FTool of
      stCenterArc: Show(CenterArcPath, False);
      stPie:
        if Abs(FStep.Sizes[0]) > 1e-6 then
          Show(CenterArcPath + [FStep.Points[0]], True);
      stPointArc: Show(PointArcPath, False);
      stRotated: if Changes then Show(RotatedPath, True);
      stFreehand: Show(FStep.Trail, False);
    end;
  FSheets.Clear;
  if (FTool = stMirror) and FModel.HasSelection then Mirrors;
  if (FTool = stAxes) and (FSnap.Kind <> skNone) and (FModel.NumOpen = 0) then
    NewAxes;
  if FTool in [stGrid..stFlip] then GuideGround(Painter);
  if FTool = stTexture then Pins;
  { Without a direction the mouse has not been over the picture yet. }
  if (FTool in [stRotate, stProtractor, stCenterArc, stPie]) and
    (Length3(FStep.Normal) > 0) then
    Protractor;
  if (FTool = stScale) and (FStep.Clicks = 0) and FModel.HasSelection then
  begin
    Box := FModel.SelectionBox;
    Half := Scale3(Sub3(Box.Max, Box.Min), 0.5);
    for I := 0 to 26 do
    begin
      if I = 13 then Continue;
      if ((I mod 3 <> 1) and (Half.X < SamePoint)) or
        ((I div 3 mod 3 <> 1) and (Half.Y < SamePoint)) or
        ((I div 9 <> 1) and (Half.Z < SamePoint)) then Continue;
      Square(Add3(Box.Center, Vector3(Half.X * (I mod 3 - 1), Half.Y * (I div 3 mod 3 - 1),
        Half.Z * (I div 9 - 1))), 3.5, $0028A028);
    end;
    if FStep.Face >= 0 then
      Square(FStep.Points[0], 6, $002828C8);
  end
  else if (FSnap.Kind <> skNone) and (Colors[FSnap.Kind] <> 0) and not (FTool in
    [stScale, stCalibrate, stLift..stFlip, stMirror]) then
    Square(FSnap.Point, 4, Colors[FSnap.Kind])
  else if FTool = stCalibrate then
  begin
    if FStep.Clicks > 0 then
      Square(FStep.Points[0], 4, PickedEdge);
    if FStep.Face >= 0 then
      Square(FStep.Current, 4, PickedEdge);
  end;
end;

procedure TSketchEditor.Prepare;
begin
  if FDirty or (FBuilt <> FModel.Revision) or
    (not FModel.Changing and (FHover <> FBuiltHover)) then
    Build;
end;

procedure TSketchEditor.AddModel(const Name: string; const Source: TSketchState);
begin
  Cancel;
  BeginStep;
  FModel.SelectNone;
  FModel.AddModel(Name, Source);
  EndStep;
end;

procedure SetUpView(View: TSceneView; Model: TSketchModel; Figure: TPersonFigure);
var
  Box: TBox3;
  I, J: Integer;
  Sections: TShownSections;

  procedure Add(const More: TBox3);
  begin
    if not More.Filled then Exit;
    Box.Include(More.Min);
    Box.Include(More.Max);
  end;

begin
  Box.Clear;
  if (Figure <> nil) and not Model.NoFigure then
    Figure.AddTo(Box);
  Add(Model.Box);
  Add(Model.DrawingBox);
  Sections := Model.ShownSections;
  for I := 0 to High(Sections) do
    for J := 0 to 3 do
      Box.Include(Sections[I].Frame[J]);
  View.Bounds := Box;
  View.ShowAxes := Model.Style.Axes;
  View.AxesPlace := Model.Axes;
  { The fog leaves nothing of the sky and the ground. }
  View.ShowSky := Model.Style.Sky and not Model.Style.Fog.Shown;
  View.GroundColor := TColor(Model.Style.GroundColor);
  if Model.Style.Fog.Shown then View.GroundColor := TColor(FogColor(Model.Style));
  View.GroundHaze := Model.Style.GroundHaze;
  View.SkyColor := TColor(Model.Style.SkyColor);
  View.HorizonColor := TColor(HorizonColor(Model.Style.SkyColor));
end;

procedure TSketchEditor.BeginPictures;
begin
  EndPictures;
  Prepare;
  FQuietModel := TSketchModel.Create;
  FQuietModel.Assign(FModel.Whole);
  FQuietModel.SelectNone;
  FQuiet := TModelShow.Create(FQuietModel);
  FQuiet.Figure := FShow.Figure;
  FQuiet.KnownPhoto := FShow.KnownPhoto;
  FQuietBuilt := FQuietModel.Revision - 1;
end;

procedure TSketchEditor.EndPictures;
begin
  FreeAndNil(FQuiet);
  FreeAndNil(FQuietModel);
  FQuietNotes := Default(TShownNotes);
  FPictureAxes := False;
end;

function TSketchEditor.TakePicture(Bitmap: TBitmap; Width, Height: Integer;
  LineScale: Double): Boolean;
var
  Alone: Boolean;
begin
  Alone := FQuiet = nil;
  if Alone then BeginPictures;
  try
    if FQuietBuilt <> FQuietModel.Revision then
    begin
      FQuiet.Style := FQuietModel.Style;
      FQuiet.Build(-1);
      FQuietNotes := FQuietModel.ShownNotes;
      FQuietBuilt := FQuietModel.Revision;
    end;
    SetUpView(FView, FQuietModel, FQuiet.Figure);
    if not FPictureAxes then FView.ShowAxes := False;
    Result := FView.CopyTo(Bitmap, Width, Height, LineScale);
  finally
    if Alone then EndPictures;
    SetUpView(FView, FModel, FShow.Figure);
  end;
end;

function TSketchEditor.TakeSample(Source: TSketchModel; Bitmap: TBitmap; Width,
  Height: Integer): Boolean;
const
  White = LongWord($FFFFFF);
var
  Style: TSketchStyle;
  Start: TSketchCamera;
begin
  EndPictures;
  Prepare;
  Start := TakeCamera(FView.Camera);
  FQuietModel := TSketchModel.Create;
  try
    FQuietModel.Assign(Source.Whole);
    FQuietModel.SelectNone;
    FQuietModel.NoFigure := True;
    Style := DefaultStyle;
    Style.Faces := fsTextured;
    Style.Sky := False;
    Style.Axes := False;
    Style.Ground := False;
    Style.GroundColor := White;
    Style.GroundHaze := 0;
    FQuietModel.Style := Style;
    FQuiet := TModelShow.Create(FQuietModel);
    FQuietBuilt := FQuietModel.Revision - 1;
    FView.Camera.Ratio := 0;
    FView.Camera.FieldOfView := 25;
    FView.Camera.Projection := pkPerspective;
    FView.Camera.LookAt(Vector3(3000, -5000, 3000), Vector3(0, 0, 0));
    FView.Camera.SetViewSize(Width, Height);
    if FQuietModel.Box.Filled then FView.Camera.ZoomExtents(FQuietModel.Box);
    { Lines are as thick as in a picture that is so high. }
    Result := TakePicture(Bitmap, Width, Height, FView.ClientHeight / Max(1, Height));
  finally
    EndPictures;
    PutCamera(Start, FView.Camera);
    SetUpView(FView, FModel, FShow.Figure);
    FView.Invalidate;
  end;
end;

procedure TSketchEditor.DrawBehind(Painter: TScenePainter);
begin
  Prepare;
  if FQuiet <> nil then
    FQuiet.DrawMarks(Painter, True)
  else
    FShow.DrawMarks(Painter, True);
end;

function TSketchEditor.PictureShow: TModelShow;
begin
  Result := FQuiet;
  if Result = nil then Result := FShow;
end;

procedure TSketchEditor.Draw(Painter: TScenePainter);
var
  I: Integer;
  New: PSketchSize;
  Section: TSketchSection;
  Shown: PSketchSection;
  Visible: TModelShow;
  Model: TSketchModel;
  Look: TSceneLook;

  { The model of a picture can be another one, with other drawings or none. }
  function IsShown(const Drawing: TSketchDrawing): Boolean;
  var
    I: Integer;
  begin
    if FQuiet = nil then Exit(not Drawing.Hidden);
    Result := False;
    for I := 0 to Model.NumDrawings - 1 do
      with Model.Drawings[I] do
        Result := Result or not Hidden and (Pointer(Image) = Pointer(Drawing.Image)) and
          (Pointer(Lines) = Pointer(Drawing.Lines));
  end;

begin
  Prepare;
  if FHidesModel and (FQuiet = nil) then
  begin
    FShow.DrawMarks(Painter, False);
    Painter.DrawFrame(FShow.HasPhoto(Painter));
    Exit;
  end;
  Visible := FShow;
  Model := FModel;
  if FQuiet <> nil then
  begin
    Visible := FQuiet;
    Model := FQuietModel;
  end
  else
    BuildGuide(Painter);
  Visible.FindShadows(Painter, Model.Shadows);
  Visible.BeginFog(Painter);
  for I := 0 to High(FShown) do
    if IsShown(FShown[I].Source) and (FShown[I].Picture <> nil) then
      Painter.DrawPicture(FShown[I].Picture);
  for I := 0 to High(FShown) do
    if IsShown(FShown[I].Source) and (FShown[I].Lines <> nil) then
    begin
      Painter.DrawText(FShown[I].Texts);
      Painter.DrawLines(FShown[I].Lines);
    end;
  if Model.Shadows.Shown and Model.Shadows.OnGround and (Model.Style.Faces <> fsWire) then
    Painter.DrawGroundShadows(Model.Style.Ground, Visible.ShadowGround);
  Visible.Draw(Painter);
  Painter.EndFog;
  if FQuiet <> nil then
  begin
    FNotes.Draw(Painter, FQuietNotes, nil);
    FSections.Draw(Painter, FQuietModel, nil);
    FQuiet.DrawMarks(Painter, False);
    Painter.DrawFrame(FQuiet.HasPhoto(Painter));
    Exit;
  end;
  New := nil;
  if (FTool = stSize) and (FStep.Clicks = 2) and Changes then
    New := @FStep.Size;
  if (FTool = stLabel) and (FStep.Clicks = 1) then
    New := @FStep.Size;
  FNotes.Draw(Painter, FShownNotes, New);
  Shown := nil;
  { Right after a click the new one is there, and another one would cover it. }
  if (FTool = stSection) and (FSnap.Kind <> skNone) and
    ((Abs(FX - FDownX) > DragReach) or (Abs(FY - FDownY) > DragReach)) then
  begin
    Section := NewSectionHere;
    Shown := @Section;
  end;
  FSections.Draw(Painter, FModel, Shown);
  FShow.DrawMarks(Painter, False);
  Painter.DrawFrame(FShow.HasPhoto(Painter));
  if (FTool = stPlace) and (FSnap.Kind <> skNone) and (FLoose.Show <> nil) then
    FShow.DrawLoose(Painter, FLoose.Show, FLoose.Content.Places, PlaceForLoose);
  Painter.DrawLines(FFrames);
  if (FTool = stMirror) and FModel.HasSelection then
  begin
    Look := NewLook;
    Look.Shaded := False;
    Look.InSun := False;
    Look.Opacity := 0.18;
    Look.Hides := False;
    Painter.DrawMesh(FSheets, Look);
  end;
  Painter.DrawLines(FGuide);
  Painter.DrawLines(FTop, True);
end;

end.
