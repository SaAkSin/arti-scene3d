{ What the user draws: points, edges between them, and flat faces between the edges. As in
  other programs of this kind, everything sticks together. An edge that crosses another one
  splits both, and edges that close a flat outline get a face. Lengths are in millimeters.

  Drawings to be traced lie beside all that and do not stick to it. Neither do guides and
  dimensions, but the ends of a dimension follow the corners that they are at.

  A part is a group or a component: points, edges, faces and other parts that do not stick to
  what is around them. It can be placed many times. While the user works in a part, its
  content takes the place of that of the model. It is in the coordinates of the world then,
  so that the tools need not know about it.

  Nothing here draws or knows the mouse. }
unit Scene3D.Sketch.Model;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Drawing, Scene3D.Sketch.Look,
  Scene3D.Sketch.Notes, Scene3D.Sketch.Section, Scene3D.Sketch.Units, Scene3D.Sketch.Hatch,
  Scene3D.Sketch.Fold;

const
  { Closer points are the same one. }
  SamePoint = 0.001;

type
  ESketchError = class(Exception);

  TIndexes = array of Integer;
  { The arrays inside of a face are never changed, only replaced, so that copies of a model
    can share them. }
  TLoops = array of TIndexes;
  TVectors = array of TVector3;

  TSketchEdge = record
    A, B: Integer;
    { Not drawn, because the faces beside it are parts of one round surface }
    Soft: Boolean;
    { The light goes over it as if there were no edge. }
    Smooth: Boolean;
    Hidden: Boolean;
    Tag: Integer;
    { Its tag is hidden. The model keeps this up to date. }
    Off: Boolean;
    { How the lines of its tag look, which the model keeps up to date, too }
    Pattern: TLinePattern;
    { The edges of a circle or an arc have the same number. Zero is none. It is negative for a
      polygon, whose corners stay sharp in what is made out of it. }
    Curve: Integer;
    { Its material, for styles that show it. Zero is the one of what it is in. }
    Paint: Integer;
    Selected: Boolean;
    Dead: Boolean;
    { The numbers of the scenes that hide it }
    HiddenIn: TArray<Integer>;
  end;

  { Where a point is in the picture of a material: three rows of four numbers for X, Y, Z and
    1. The first two are divided by the third one. Then the picture is 1 wide and high. Nil
    lets it begin at the origin. The numbers are never changed, only replaced. }
  TTextureMap = array of Double;

  { The numbers of materials and tags count from 1, and 0 is none. The tag is here because
    the parts that a face is cut into keep it, as they keep the materials. }
  TFacePaint = record
    Front, Back: Integer;
    FrontMap, BackMap: TTextureMap;
    Tag: Integer;
    { Its tag is hidden, as for an edge. }
    Off: Boolean;
    { It throws no shadow, and none is seen on it. }
    NoCast, NoReceive: Boolean;
    { The picture goes through space like the light of a projector. Whoever takes it from here
      paints other faces with the same map, whatever way they look. }
    FrontProjected, BackProjected: Boolean;
  end;

  TPlaces3 = array of TPlace3;

  { How the picture of a face lies in the world, to go on with it on other ones }
  TTextureSample = record
    { Nil when it lies as it does by itself }
    Map: TTextureMap;
    { Of the side that was seen }
    Normal: TVector3;
    { The outline of the face }
    Outline: TVectors;
    Projected: Boolean;
  end;

  TSketchFace = record
    { The outline, against the clock when seen from the front, and then the holes }
    Loops: TLoops;
    Normal: TVector3;
    Paint: TFacePaint;
    Hidden: Boolean;
    Selected: Boolean;
    Dead: Boolean;
    { As for an edge }
    HiddenIn: TArray<Integer>;
  end;

  { Changes how a face is painted. World leads from there to the world. False when it stays as it
    is. }
  TRepaintEvent = function(const Points: TVectors; const Face: TSketchFace;
    const World: TPlace3; var Paint: TFacePaint): Boolean of object;

  { A part at one place }
  TSketchPlace = record
    Part: Integer;
    Place: TPlace3;
    Name: string;
    { For the faces inside that have no material }
    Paint: Integer;
    Hidden: Boolean;
    Tag: Integer;
    { Its tag is hidden, as for an edge. }
    Off: Boolean;
    { As for a face, and for all that is inside }
    NoCast, NoReceive: Boolean;
    { Nothing can move, change or erase it. }
    Locked: Boolean;
    Selected: Boolean;
    Dead: Boolean;
    { The numbers of the scenes that hide it }
    HiddenIn: TArray<Integer>;
    { Where it is cut, for all that is inside and has none itself }
    Hatch: TSketchHatches;
  end;

  TSketchEdges = array of TSketchEdge;
  TSketchFaces = array of TSketchFace;
  TSketchPlaces = array of TSketchPlace;

  TSketchContent = record
    Points: TVectors;
    Edges: TSketchEdges;
    Faces: TSketchFaces;
    Places: TSketchPlaces;
    Guides: TSketchGuides;
    Sizes: TSketchSizes;
    { They only cut what is in this content. }
    Sections: TSketchSections;
  end;

  { The arrays of its content are never changed, only replaced. }
  TSketchPart = record
    Name: string;
    { The copies of a group are not changed with it, those of a component are. }
    IsGroup: Boolean;
    { Always shows its front to the camera, as people and trees made of a picture do. Its
      shadow is as if it showed the front to the sun, or with OwnShadow that of what the
      camera sees. }
    Turns, OwnShadow: Boolean;
    Content: TSketchContent;
    { Around the points, without the parts inside }
    Box: TBox3;
    { Another number for each content }
    Version: Integer;
    { What its letters were made of, as Scene3D.Sketch.Letters writes it, for making them
      again. Empty for everything else, and after a change inside. }
    Letters: string;
    { The same for things along a path, as Scene3D.Sketch.Along writes it. When one of its
      groups is changed, all copies of it change. }
    Copies: string;
  end;
  TSketchParts = array of TSketchPart;

  { What the colors of a picture are changed by, to come close to the color of the material }
  TRecolor = (rcNone, rcShift, rcTint);

  TSketchMaterial = record
    Name: string;
    { Red, green and blue, from the lowest byte }
    Color: LongWord;
    Opacity: Double;
    { The file of a picture, and how large it is in millimeters }
    Image: TBytes;
    Width, Height: Double;
    Recolor: TRecolor;
    { The color that the picture counts as when it is recolored, or 0 for what it has on
      average }
    Average: LongWord;
    { From 0 to 1. Both count only with real light. }
    Metal, Rough: Double;
    { Where groups and components with this material are cut. That of a face does not count. }
    Hatch: TSketchHatches;
  end;
  TSketchMaterials = array of TSketchMaterial;

  { A name for things that are shown and hidden together }
  TSketchTag = record
    Name: string;
    Hidden: Boolean;
    { How its edges look }
    Pattern: TLinePattern;
    { What everything in it looks like when the style shows the tags by their colors }
    Color: LongWord;
    { The number of the folder that it is in, from 1, or 0 }
    Folder: Integer;
  end;
  TSketchTags = array of TSketchTag;

  { Holds tags and other folders. A hidden one hides all that is in it, but the tags still
    know what they were themselves. }
  TSketchTagFolder = record
    Name: string;
    Hidden: Boolean;
    { Lists of the tags do not show what is in it. }
    Closed: Boolean;
    { The one around it, or 0 }
    Folder: Integer;
  end;
  TSketchTagFolders = array of TSketchTagFolder;

  { A part that the user works in }
  TOpenPart = record
    { What is around it, and which of its places the part is at }
    Outer: TSketchContent;
    Index: Integer;
    World: TPlace3;
  end;

  TSketchState = record
    { The content of the part that is open, or else of the model }
    Points: TVectors;
    Edges: TSketchEdges;
    Faces: TSketchFaces;
    Places: TSketchPlaces;
    Guides: TSketchGuides;
    Sizes: TSketchSizes;
    Sections: TSketchSections;
    Open: array of TOpenPart;
    Parts: TSketchParts;
    Materials: TSketchMaterials;
    Tags: TSketchTags;
    TagFolders: TSketchTagFolders;
    { Of what has no tag }
    UntaggedColor: LongWord;
    Scenes: TSketchScenes;
    { How it is shown now, which Undo leaves as it is }
    View: TSketchView;
    Drawings: array of TSketchDrawing;
    LastSection: Integer;
    LastScene: Integer;
    LastCurve: Integer;
    { How lengths are written, which Undo leaves as it is, too }
    Units: TSketchUnits;
    { How the scenes follow each other, the same }
    Tour: TTourStyle;
    { The same }
    About: TSketchAbout;
    { Without the person that shows how large things are }
    NoFigure: Boolean;
    { Where the user put the axes. With only zeros they are the usual ones. }
    Axes: TPlace3;
    { What is selected was only selected for the step that follows. }
    Picked: Boolean;
    { Tells one state of the model from every other }
    Change: Integer;
  end;
  TSketchStates = array of TSketchState;

  { What a line goes through that a face follows }
  TSketchPath = record
    Points: TVectors;
    { For each part of it the number of the circle or arc, or zero. A closed path has one
      more, back to the first point. }
    Curves: TIndexes;
    Closed: Boolean;
  end;

  { What becomes of a face that a new outline covers. crTurn makes a hole in it. crMeet does
    so only when it looks the other way, because then nothing is left between the two spaces.
    crFill keeps it, and turns it as the new one. crKeep leaves it as it is. crJoin does the
    same, but what the new outline covers as a whole takes its paint, and one with the very
    same outline gives way to the new one. }
  TCoverRule = (crTurn, crMeet, crFill, crKeep, crJoin);

  { A new outline that is added to a plane: what it covers becomes a face when it is empty }
  TPlaneChange = record
    Used: Boolean;
    Rule: TCoverRule;
    Loops: array of TVectors;
    Normal: TVector3;
    Paint: TFacePaint;
  end;

  { What to do with a setting of what is selected }
  TShadeChange = (scKeep, scOff, scOn);

  TIndexLists = array of TIndexes;

  { The guides and dimensions that are seen, wherever they belong to, in the world }
  TShownSection = record
    { Where it is in the model }
    Section: TSketchSection;
    Frame: TSectionFrame;
    { Of the box of what it cuts, from corner to corner }
    Size: Double;
    Cuts: Boolean;
    { Among those of what is worked on, or -1 }
    Index: Integer;
  end;
  TShownSections = array of TShownSection;

  TShownNotes = record
    Guides: TSketchGuides;
    Sizes: TSketchSizes;
    { Their numbers in what is worked on, or -1 when they are in a part, and -2 when they
      are around the open one }
    GuideOwners, SizeOwners: TIndexes;
    GuideColors, SizeColors: TArray<LongWord>;
    { The section planes that cut each of the guides }
    GuideCuts: array of TCutPlanes;
    { For the texts }
    Units: TSketchUnits;
  end;

  { A circle or an arc }
  TSketchRound = record
    Center, Normal: TVector3;
    Radius: Double;
    Corners: TVectors;
    { It is closed. }
    Whole: Boolean;
  end;

  { What was selected at some time, to be put into a model again, also into another one. It
    keeps the lists that its numbers belong to. }
  TSketchClip = record
    { It lies where it was in the world. }
    Content: TSketchContent;
    Drawings: array of TSketchDrawing;
    Parts: TSketchParts;
    Materials: TSketchMaterials;
    Tags: TSketchTags;
    { The model that it comes from, see TSketchModel.Document }
    Document: Integer;
    { The point that one has it by: the lowest corner of the box around it }
    Spot: TVector3;
    Filled: Boolean;
  end;

  { Which edges are soft }
  TSoftening = record
    { The largest angle between the two faces, in degrees. With 0 no edge is soft. }
    Angle: Double;
    { The faces look round there, too. }
    Smooth: Boolean;
    { Also between faces in one plane }
    Flat: Boolean;
  end;

  { What happens to everything that has a material or a tag }
  TContentChange = record
    { The new number for each old one, from 1. Nil leaves them. }
    Materials, Tags: TIndexes;
    { The pictures of this material get so many times as wide and high. Zero is none. }
    Stretched: Integer;
    Across, Up: Double;
  end;

  { A model that waits while another one is in its place, with all that Undo and Redo know }
  TSketchMemory = class
  private
    FState: TSketchState;
    FUndo, FRedo: TSketchStates;
    { Zero as long as there is none }
    FDocument: Integer;
  public
    { What waits, such as to be saved }
    function Copy: TSketchState;
    property Change: Integer read FState.Change;
  end;

  TSketchModel = class
  private
    FState: TSketchState;
    FUndo, FRedo: TSketchStates;
    FChanging: Boolean;
    FRevision: Integer;
    FLastChange: Integer;
    FDocument: Integer;
    FOverlooks: Boolean;
    { The edges that the current change made or touched }
    FTouched: TIndexes;
    { The points that the last move changed, for Settle }
    FMoved: TArray<Boolean>;
    { The boxes of the parts with the parts inside, for FBoxParts }
    FBoxes: array of TBox3;
    FBoxParts: TSketchParts;
    { Whether a part has guides or dimensions, also in the parts inside }
    FNoted: array of Boolean;
    procedure FindBoxes;
    function GetPart(Index: Integer): TSketchPart;
    function GetPlace(Index: Integer): TSketchPlace;
    function GetMaterial(Index: Integer): TSketchMaterial;
    function PartCount: Integer;
    function PlaceCount: Integer;
    function MaterialCount: Integer;
    function GetTag(Index: Integer): TSketchTag;
    function TagCount: Integer;
    function GetTagFolder(Index: Integer): TSketchTagFolder;
    function TagFolderCount: Integer;
    function PatternOf(Tag: Integer): TLinePattern;
    procedure SetUntaggedColor(Color: LongWord);
    function GetScene(Index: Integer): TSketchScene;
    function SceneCount: Integer;
    procedure SetStyle(const Value: TSketchStyle);
    procedure SetShadows(const Value: TSketchShadows);
    function GetAxes: TPlace3;
    procedure SetUnits(const Value: TSketchUnits);
    procedure SetTour(const Value: TTourStyle);
    procedure SetAbout(const Value: TSketchAbout);
    procedure SetNoFigure(Value: Boolean);
    { Hides what the scene with this number hides, and shows everything else, or, with Store,
      tells everything whether it is hidden in this scene from now on }
    procedure UseHiding(Scene: Integer; Store: Boolean);
    { Gives a new scene its number, and stores what is hidden now }
    procedure NumberScene(Index: Integer);
    { No state is the one that was saved any more. }
    procedure ViewChanged;
    procedure ReplaceState(const State: TSketchState);
    procedure PaintSide(var Paint: TFacePaint; const Normal: TVector3; Material: Integer;
      Back: Boolean);
    { In the whole model. It also finds out again what is hidden by its tag. }
    procedure ChangeContents(const Change: TContentChange);
    { The same in one content. The arrays can be those of a state for Undo, and are copied
      before they change. False when nothing did. }
    function ChangeContent(var Content: TSketchContent; const Change: TContentChange): Boolean;
    function OpenCount: Integer;
    { Rigid marks the points that go along unbent. }
    procedure MovePlaces(const Change: TPlace3; const Rigid: TArray<Boolean>);
    procedure Put(const Content: TSketchContent; const Way: TVector3; OnlySelected: Boolean);
    { The edges that are Needed, with new numbers for their curves }
    procedure PutEdges(const Content: TSketchContent; const Way: TVector3;
      const Needed: array of Boolean);
    procedure AddPart(IsGroup: Boolean; const Name: string; const Content: TSketchContent;
      const Lay: TPlace3);
    procedure StoreParts;
    { No number of a curve is used twice. }
    function WithOwnCurves(const Content: TSketchContent): TSketchContent;
    function GetGuide(Index: Integer): TSketchGuide;
    function GetSize(Index: Integer): TSketchSize;
    function GuideCount: Integer;
    function SizeCount: Integer;
    { Moves the selected guides and dimensions, and the ends of all dimensions that were at
      something that moved. Old is what was there before. }
    procedure MoveNotes(const Old: TSketchContent; const Change: TPlace3);
    function EdgeCount: Integer;
    function FaceCount: Integer;
    function GetEdge(Index: Integer): TSketchEdge;
    function GetFace(Index: Integer): TSketchFace;
    function GetPoint(Index: Integer): TVector3;
    function PointCount: Integer;
    function SectionCount: Integer;
    function GetSection(Index: Integer): TSketchSection;
    { The part of a ray where nothing is cut away. False when there is none. }
    { What the planes leave of a ray for the content of an open part, or of the model with
      Level 0. False when nothing is left. }
    function UnrollFaces(const Faces: TIndexes; Back: Boolean; const Around: TIndexLists;
      out Places: TPlaces3): Boolean;
    function CutRay(const Ray: TRay3; Level: Integer; out Start, Stop: Double): Boolean;
    procedure MoveSections(const Change: TPlace3; OnlySelected: Boolean);
    function NewSectionNumber: Integer;
    { Of those in this content only this one cuts, or none with 0. }
    procedure UseSection(Number: Integer);
    function DrawingCount: Integer;
    function GetDrawing(Index: Integer): TSketchDrawing;
    function NewEdge(A, B: Integer; Curve: Integer; Soft: Boolean): Integer;
    procedure AddPath(const Path: array of TVector3; Closed: Boolean; Curve: Integer);
    { A number for a curve of the same kind. 0 stays 0. }
    function NewCurve(Like: Integer): Integer;
    function NewPoint(const P: TVector3): Integer;
    procedure AddFace(const Loops: TLoops; const Normal: TVector3; Selected: Boolean;
      const Paint: TFacePaint);
    procedure Compact;
    procedure HealPoints(const Points: TIndexes);
    procedure JoinPaint(A, B: Integer);
    procedure MergeFaces(Edge: Integer);
    procedure MergeAlike(Edge: Integer);
    procedure FixFaces(const Moved: array of Boolean; const Before: TVectors);
    procedure ResolvePlane(const Origin, Normal: TVector3; const Drawn: TIndexes;
      const Change: TPlaneChange);
    procedure SplitEdge(Edge, Point: Integer);
    procedure WeldPoints(var Moved: TArray<Boolean>);
    function SelectedPoints: TIndexes;
    { Gives it another number, for a content that is different now }
    procedure TouchPart(Part: Integer);
    function SoftenPlaces(var Places: TSketchPlaces; Within, Again: Boolean;
      var Done: TArray<Boolean>; const Softening: TSoftening): Boolean;
    function WorldAt(const Path: TIndexes): TPlace3;
    { Whether it or something around it cannot be changed }
    function IsFixedAt(const Path: TIndexes): Boolean;
    { The part with this path, where a change does not reach other groups. -1 is the model. }
    function OwnPart(const Path: TIndexes): Integer;
    { Between these two the parts that were open are closed, and the change can reach all.
      Then the same ones are open again, with Path for other numbers. }
    procedure BeginWhole(out Path: TIndexes; out Old: TSketchContent);
    procedure EndWhole(const Path: TIndexes; const Old: TSketchContent);
    procedure SetPlaceAt(const Path: TIndexes; const Place: TSketchPlace);
    function HoldsPart(Part, Inner: Integer): Boolean;
  public
    constructor Create;
    procedure Clear;
    { All changes go between these two. BeginChange remembers the model for Undo. }
    procedure BeginChange;
    procedure EndChange;
    { Takes the changes since BeginChange back, but goes on with the change }
    procedure RestartChange;
    { Ends the change as if it had never begun }
    procedure CancelChange;
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    procedure Undo;
    procedure Redo;
    { For after EndChange: what was selected before the change was selected only for it. }
    procedure MarkPicked;
    { For after Undo: selects nothing if that was so. }
    procedure DropPicked;
    function Copy: TSketchState;
    { Replaces everything, and forgets what could be undone }
    procedure Assign(const State: TSketchState);
    { Puts what waits in Memory here, and what was here into Memory. From a new Memory comes an
      empty model. }
    procedure Exchange(Memory: TSketchMemory);

    { Adds an edge, split where it meets others. The parts are added to Touched. }
    procedure AddEdge(const P, Q: TVector3; Curve: Integer = 0; Soft: Boolean = False);
    { Makes faces between the edges that were added since BeginChange }
    procedure CloseFaces;
    { Adds edges from point to point and makes faces }
    procedure DrawPath(const Path: array of TVector3; Closed, Round: Boolean);
    { Its edges belong together, too, but it keeps its corners. }
    procedure DrawPolygon(const Corners: array of TVector3);
    { Moves a face along its normal, with new faces at its sides }
    procedure PushPull(Face: Integer; Distance: Double);
    { Moves a face along a path. The space that it goes through becomes a body, or is cut out
      of the one that the face belongs to. False when the path does not fit, and then nothing
      has changed. }
    function FollowMe(Face: Integer; const Path: TSketchPath): Boolean;
    { Whether a face can go in at all. Where it makes a sharp corner with the next one, it
      would leave the body at once. }
    function GoesIn(Face: Integer): Boolean;
    { How far a face can go in before it comes out at the other side. Zero is no limit. }
    function Depth(Face: Integer): Double;
    { Draws the outline of a face again, further inside or, with less than zero, outside }
    procedure OffsetFace(Face: Integer; Distance: Double);
    { Draws a path in a plane again, to the left of its way when it is seen against the normal,
      or with less than zero to the right }
    procedure OffsetPath(const Way: TSketchPath; const Normal: TVector3; Distance: Double);
    procedure EraseEdge(Edge: Integer);
    { Joins edges that go straight on at one of the first points where nothing else is }
    procedure JoinEdges(Count: Integer);
    procedure EraseFace(Face: Integer);
    procedure EraseSelected;

    { Makes a part of what is selected, and selects it }
    { The part gets the directions of the axes. }
    procedure MakePart(IsGroup: Boolean; const Name: string);
    { Puts the axes somewhere else. This belongs between BeginChange and EndChange. X stays as
      it is, and Y becomes level with it and at a right angle. NoPlace3 brings the usual ones
      back. }
    procedure SetAxes(const Value: TPlace3);
    { A new group at the end of the places, with this content as it lies in the world }
    function AddGroup(const Name: string; const Content: TSketchContent): Integer;
    { The same with content that lies at the origin and is put somewhere, also as a new
      component. It is selected. }
    function AddPlaced(IsGroup: Boolean; const Name: string; const Content: TSketchContent;
      const Place: TPlace3; const Letters: string = ''; const Copies: string = ''): Integer;
    { Gives a placed part other letters, and all of its copies when it is a component }
    procedure RemakePart(Place: Integer; const Content: TSketchContent;
      const Letters: string; const Copies: string = '');
    { Gives this place a part that no other place has }
    procedure MakeOwn(Place: Integer);
    { Another model as a component where it lies, with its materials and tags. A model of
      just one part becomes that part. It is selected. }
    function AddModel(const Name: string; const Source: TSketchState): Integer;
    { What is in a part as it lies in the world, with the material and the tag of the part
      where it has none }
    function PlacedContent(Index: Integer; WithTag: Boolean = True): TSketchContent;
    { What is in a part as it lies in the world, and nothing else }
    function PartContent(Index: Integer): TSketchContent;
    { Puts something else into a part, given as it lies in the world, or with -1 into what is
      open. The copies of a component change, too. }
    procedure ReplaceContent(Index: Integer; const Content: TSketchContent);
    procedure ErasePlace(Index: Integer);
    { Adds only the edges, split where they meet others }
    procedure AddEdges(const Content: TSketchContent);
    { Makes a face of every part that the edges cut a plane into }
    procedure FillPlane(const Origin, Normal: TVector3);
    { Makes edges that were added since BeginChange cut faces, but no new ones where they are
      closed without a face }
    procedure SplitFaces;
    { Puts the content of the selected parts in their place }
    procedure ExplodeSelected;
    { Goes into a part. False when it is flat, so that nothing can be drawn there. }
    function OpenPart(Index: Integer): Boolean;
    { Goes out of the part that was opened last, and selects it }
    procedure ClosePart;
    { The whole model without a part that is open, to be saved }
    function Whole: TSketchState;
    procedure SelectPlace(Index: Integer; Value: Boolean);
    function TakeSelected: TSketchClip;
    { The content of a clip with the numbers of this model, which gets what it does not have
      yet. The clip then has the numbers of this model, too, so that a component that is put
      in twice is the same one. False when it would be inside of itself. }
    function AdoptClip(var Clip: TSketchClip): Boolean;
    { Puts in what AdoptClip has prepared, and selects it }
    procedure PutClip(const Clip: TSketchClip; const Way: TVector3);
    { Turns it over to the other side of a plane that is across an axis, or puts a copy
      there, which is selected then }
    procedure MirrorSelected(const Origin, Normal: TVector3; Copies: Boolean);
    procedure LockSelected(Value: Boolean);
    { What was selected is not any more, and everything else that is seen is }
    procedure InvertSelection;
    { Removes the materials, tags and components that nothing uses, and tells how many }
    procedure Purge(out NumParts, NumMaterials, NumTags: Integer);
    { Gives the selected components a part of their own, so that the others stay as they are }
    procedure MakeUnique;
    { The nearest part that the ray meets with a face, or -1 }
    function PlaceAt(const Ray: TRay3; out Distance: Double): Integer; overload;
    function PlaceAt(const Ray: TRay3; out Distance: Double; out Normal: TVector3): Integer;
      overload;
    { Whether anything is there, also outside of the open part }
    function Meets(const Ray: TRay3; out Distance: Double): Boolean; overload;
    function Meets(const Ray: TRay3; out Distance: Double; out Normal: TVector3): Boolean;
      overload;
    { Where a part is that always faces the camera. Rays of a picture tell where that is. }
    function TurnedPlace(const Place: TSketchPlace; const Ray: TRay3): TPlace3;
    { The same for its shadow, with the ray of the sun }
    function TurnedToSun(const Place: TSketchPlace; const Ray: TRay3): TPlace3;
    { Around a part with the parts inside, where it is not placed yet }
    function PartBox(Part: Integer): TBox3;
    function PlacedBox(Index: Integer): TBox3;
    { What is in the open part, or else in the model }
    function Content: TSketchContent;
    { What is outside of the open parts, from the outermost one }
    function OpenPartAt(Level: Integer): TOpenPart;

    { The names of materials are never the same. The number is that of the new one. }
    function AddMaterial(const Material: TSketchMaterial): Integer;
    procedure ChangeMaterial(Index: Integer; const Material: TSketchMaterial);
    { What has it gets none. }
    procedure RemoveMaterial(Index: Integer);
    { Zero when there is none with this name }
    function FindMaterial(const Name: string): Integer;
    { The number of one that is the same in everything, or zero }
    function FindSame(const Material: TSketchMaterial): Integer;
    function AllMaterials: TSketchMaterials;
    procedure PaintFace(Face, Material: Integer; Back: Boolean);
    { How a picture lies by itself inside of this many open parts. It begins at the origin of
      the innermost one, which is somewhere else in the world. }
    function OpenMap(Level: Integer; const Normal: TVector3; Material: Integer): TTextureMap;
    { Where the picture of a side lies, also when it lies as it does by itself. False
      without a picture. See Scene3D.Sketch.Texture for how to change it. }
    function TextureOf(Face: Integer; Back: Boolean; out Map: TTextureMap): Boolean;
    procedure PlaceTexture(Face: Integer; Back: Boolean; const Map: TTextureMap);
    { Paints faces together, so that a picture goes on from one to the next as SketchUp does
      it: along the arc on the side of a cylinder, and with a picture that was taken from a
      face as Sample tells. The surface with the face First begins there. }
    procedure PaintFaces(const Faces: TIndexes; Material: Integer; Back: Boolean;
      const Sample: TTextureSample; First: Integer = -1); overload;
    procedure PaintFaces(const Faces: TIndexes; Material: Integer; Back: Boolean); overload;
    function IsProjected(Face: Integer; Back: Boolean): Boolean;
    procedure ProjectTexture(Face: Integer; Back, Value: Boolean);
    { The faces with the same material as one side of this one that are connected with it. With
      Whole they can also be connected by others. }
    function FacesLike(Face: Integer; Back, Whole: Boolean): TIndexes;
    { For the faces inside that have no material }
    procedure PaintPlace(Index, Material: Integer);
    { For where it is cut. Empty for none. }
    procedure HatchPlace(Index: Integer; const Hatch: TSketchHatches);
    { All selected groups, components and section planes }
    procedure HatchSelected(const Hatch: TSketchHatches);
    { The first one of them. False when nothing is selected that can have a hatch. }
    function FindHatch(out Hatch: TSketchHatches): Boolean;
    { What a part shows where it is cut: its own hatch, or that of its material }
    function HatchOf(const Item: TSketchPlace): TSketchHatches;
    { Changes a hatch in all that has it, also in the styles }
    procedure ReplaceHatch(const Old, New: TSketchHatch);
    { All that something in the model has, each one once }
    function Hatches: TSketchHatches;
    { Lets Change paint all faces that are seen, or only what is selected, also inside of
      parts. Those that a component shares are painted everywhere. }
    procedure RepaintFaces(OnlySelected: Boolean; Change: TRepaintEvent);
    procedure PaintEdge(Edge, Material: Integer);
    procedure PaintSize(Size, Material: Integer);
    procedure PaintSelected(Material: Integer; Back: Boolean); overload;
    procedure PaintSelected(Material: Integer; Back: Boolean;
      const Sample: TTextureSample); overload;
    { What a ray meets first: the number of its material, also inside of parts, or -1 }
    function MaterialAt(const Ray: TRay3): Integer; overload;
    function MaterialAt(const Ray: TRay3; out Sample: TTextureSample): Integer; overload;
    function AddTag(const Name: string): Integer;
    procedure ChangeTag(Index: Integer; const Tag: TSketchTag);
    procedure RemoveTag(Index: Integer);
    { Around is the folder that it is made in, or 0. }
    function AddTagFolder(const Name: string; Around: Integer = 0): Integer;
    { Raises ESketchError for a folder in itself }
    procedure ChangeTagFolder(Index: Integer; const Folder: TSketchTagFolder);
    { What is in it goes to the folder around it. }
    procedure RemoveTagFolder(Index: Integer);
    { Opens or closes it in lists. This is no step for Undo. }
    procedure CloseTagFolder(Index: Integer; Closed: Boolean);
    { Hidden things can be seen in some styles. }
    function IsShown(const Place: TSketchPlace): Boolean;
    { The same for a face, an edge, a guide or a dimension }
    function IsSeen(Hidden: Boolean): Boolean;
    { Hidden by itself or by a folder around it }
    function IsOff(Tag: Integer): Boolean;
    { Also of Tag 0, which is what has none }
    function TagColor(Tag: Integer): LongWord;
    { The one that things without a tag show inside of so many open parts, or 0 }
    function OpenTag(Level: Integer): Integer;
    function IsFolderOff(Folder: Integer): Boolean;
    { Whether the selected faces and parts throw shadows, and whether some are seen on them }
    procedure ShadeSelected(Casts, Receives: TShadeChange);
    { Gives a tag to what is selected }
    procedure TagSelected(Tag: Integer);
    { Everything with a tag gets another one, also inside of parts. Without a tag, Old = 0, it
      is only what lies directly in the part that is open or in the model. }
    procedure ReplaceTag(Old, Tag: Integer);
    { All places of a part, wherever they are }
    procedure TagPlacesOf(Part, Tag: Integer);
    { Not what is locked }
    procedure HideSelected;
    { Shows again what is selected, which one can do while hidden things are seen }
    procedure ShowSelected;
    { Shows what HideSelected hid, but not what its tag hides }
    procedure ShowAll;
    { Hides the tags with these numbers and shows all others, and the same with folders in
      the second one. This is no step for Undo. }
    procedure ShowTags(const Hidden: array of Integer); overload;
    procedure ShowTags(const Hidden, HiddenFolders: array of Integer); overload;
    { What the model looks like now, for a scene with this camera. What is hidden is only
      stored when the scene is added or changed. }
    function TakeScene(const Name: string; const Camera: TSketchCamera): TSketchScene;
    { Before the scene with this number }
    procedure AddScene(Index: Integer; const Scene: TSketchScene);
    procedure ChangeScene(Index: Integer; const Scene: TSketchScene);
    { Has what the model looks like now, but the same name and times, and it still leaves out
      what it left out }
    procedure UpdateScene(Index: Integer; const Camera: TSketchCamera);
    procedure RemoveScene(Index: Integer);
    { The camera that the model is saved with }
    procedure SetCamera(const Value: TSketchCamera);
    { Shows the model as it was in a scene, but leaves the camera to the program. This is no
      step for Undo, and does not count as a change. }
    procedure ShowScene(Index: Integer);
    { What a scene remembers. Without the camera, the one of the scene itself is not to be used. }
    function SceneParts(Index: Integer): TSceneParts;
    { Whether the tour goes there, and its times }
    procedure SetSceneTour(Index: Integer; const Value: TSceneTour);
    { It keeps what it had for the parts that it no longer remembers. What it never had is taken
      as it is now. }
    procedure SetSceneParts(Index: Integer; Parts: TSceneParts; const Camera: TSketchCamera);
    { The name of a group, or that of a component for all places where it is }
    procedure NamePlace(Index: Integer; const Name: string);

    { What is selected goes to new places, and what is connected follows. Circles, polygons and
      arcs stay what they are: one of which any point goes goes as a whole, but an arc of which
      only one end goes turns and stretches around the other. }
    procedure MoveSelected(const Way: TVector3);
    { Moves a single corner, and the edges and faces go along. So do the curves, as above. }
    procedure MovePoint(Point: Integer; const Way: TVector3);
    { The same with several ones that go to different places }
    procedure PutPoints(const Points: TIndexes; const Places: TVectors);
    { Where these points, or what is selected when there are none, can go without folding a
      face: 3 is anywhere, 2 in the plane whose normal is Way, 1 along Way, and 0 nowhere. The
      end of what was pushed out of a face with round or polygon sides only goes along these. }
    function WaysOf(Points: TIndexes; out Way: TVector3): Integer;
    { Marks all points that go when these, or what is selected when there are none, do }
    function GoingWith(Points: TIndexes): TArray<Boolean>;
    procedure RotateSelected(const Center, Axis: TVector3; Angle: Double);
    procedure ScaleSelected(const Center, Factors: TVector3);
    { After one of the moves above: cuts edges and faces where what moved now meets others in
      one plane. While the mouse still moves it, that would be too early. }
    procedure Settle;
    { Adds a copy at another place. The copy is selected then. }
    procedure CopySelected(const Way: TVector3);
    { Turns faces over, and lets section planes cut the other side away }
    procedure ReverseSelected;

    function AddGuide(const Guide: TSketchGuide): Integer;
    { All that are in the open part, or else in the model }
    procedure EraseGuides;
    procedure EraseGuide(Index: Integer);
    procedure SelectGuide(Index: Integer; Value: Boolean);
    function AddSize(const Size: TSketchSize): Integer;
    procedure ChangeSize(Index: Integer; const Size: TSketchSize);
    procedure EraseSize(Index: Integer);
    procedure SelectSize(Index: Integer; Value: Boolean);
    { Without those that are hidden }
    function ShownNotes: TShownNotes;
    { Those that are not hidden, and none when the style has none }
    function ShownSections: TShownSections;
    { False when the edge does not belong to a circle or an arc }
    function FindRound(Edge: Integer; out Round: TSketchRound): Boolean;
    { Makes everything larger or smaller, around the origin. In an open part it is only what
      is in there. }
    procedure Resize(Factor: Double);

    procedure AddDrawing(const Drawing: TSketchDrawing);
    { Makes it larger or smaller around a point }
    procedure ScaleDrawing(Index: Integer; const Center: TVector3; Factor: Double);
    { Hides the selected ones, or all when none is selected }
    procedure HideDrawings;
    procedure ShowDrawings;
    procedure SelectDrawing(Index: Integer; Value: Boolean);
    { The nearest drawing that the ray meets and that is not hidden, or -1 }
    function DrawingAt(const Ray: TRay3; out Distance: Double): Integer;

    { Those of the open part, or else of the model. Adds a plane with a number of its own,
      which is the only one of these that cuts from now on. }
    function AddSection(const Section: TSketchSection): Integer;
    { Its number stays as it is. }
    procedure ChangeSection(Index: Integer; const Section: TSketchSection);
    procedure EraseSection(Index: Integer);
    procedure SelectSection(Index: Integer; Value: Boolean);
    { The one that cuts, or -1, also when the style shows no cuts. This is no step for Undo. }
    function ActiveSection: Integer;
    procedure ActivateSection(Index: Integer);
    { The number that the next one gets }
    function NextSection: Integer;
    { Whether one of them cuts now }
    function FindCut(out Plane: TCutPlane): Boolean;
    { The plane that cuts a content, where that content is }
    function CutOf(const Content: TSketchContent; out Plane: TCutPlane): Boolean;
    { All planes that cut the content of an open part, also those around it. Level is how many
      open parts it is in. }
    function CutsAt(Level: Integer): TCutPlanes;
    function IsCutAway(const P: TVector3): Boolean; overload;
    function IsCutAway(const Box: TBox3): Boolean; overload;

    procedure SelectNone;
    { All but the drawings, which are only to be traced }
    procedure SelectAll;
    { An edge of a circle stands for the whole one. }
    procedure SelectEdge(Edge: Integer; Value: Boolean);
    procedure SelectFace(Face: Integer; Value: Boolean);
    { Together with the faces that look like one with it, see SurfaceOf }
    procedure SelectSurface(Face: Integer; Value: Boolean);
    { Selects everything that is connected with the selection }
    procedure SelectConnected;
    function HasSelection: Boolean;
    function SelectionBox: TBox3;

    function EdgeBetween(A, B: Integer): Integer;
    { The faces that have this edge in an outline }
    function FacesAt(Edge: Integer): TIndexes;
    { The same for all edges at once }
    function AllFacesAt: TIndexLists;
    { For each face the first one of its surface: soft edges join faces to one, as the side of
      a cylinder. Hidden faces stay alone. }
    function AllSurfaces: TIndexes;
    { The faces of the surface that this one belongs to, with itself }
    function SurfaceOf(Face: Integer): TIndexes;
    function FaceVectors(Face: Integer; Loop: Integer = 0): TVectors;
    { Three points for each triangle, as indexes of points }
    function Triangulate(Face: Integer): TIndexes;
    function FaceArea(Face: Integer): Double;
    function EdgeLength(Edge: Integer): Double;
    { The space inside, when the faces close it and look outside }
    function Volume: Double;
    { Without the drawings }
    function Box: TBox3;
    { Those that are not hidden }
    function DrawingBox: TBox3;
    { The nearest face that the ray meets, or -1 }
    function FaceAt(const Ray: TRay3; out Distance: Double): Integer;

    { Makes edges soft whose two faces make a small enough angle, and all others sharp again:
      those that are selected or between selected faces, and all in the selected groups and
      components. The other copies of a group stay as they are. False when all of them are
      like that already. }
    function SoftenSelected(const Softening: TSoftening): Boolean;
    { Whether there is something that SoftenSelected can change }
    function CanSoften: Boolean;

    { Groups and components anywhere in the model are told by a path: the number of the place
      in the model, that of the next one in the part there, and so on. These are the ones that
      are open. }
    function OpenPath: TIndexes;
    { False when there is none. It is placed in what is around it. }
    function FindPlace(const Path: TIndexes; out Place: TSketchPlace): Boolean;
    { Closes and opens parts until this one is open. False when it goes only a part of the
      way, as a flat part cannot be opened. This is no step for Undo. }
    function GoInto(const Path: TIndexes): Boolean;
    { These are steps of their own, without BeginChange. What is open stays so. Nothing that is
      locked, or inside of something locked, is changed. False when nothing was changed. }
    function NameAt(const Path: TIndexes; const Name: string): Boolean;
    function HideAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
    function LockAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
    { Puts them into another group or component, or with an empty path into the model. They stay
      where they are in the world. Moved are their new paths. False when one would be inside of
      itself. }
    function MoveInto(const Paths: array of TIndexes; const Target: TIndexes;
      out Moved: TIndexLists): Boolean;

    { How often a part is placed. Inside of a component that is there several times it counts
      once. }
    function CountPlaces(Part: Integer): Integer;
    { The edges and faces that one sees of it, with those of the parts inside }
    procedure CountPart(Part: Integer; out Edges, Faces: Integer);
    { All of this part that are seen in what is open }
    procedure SelectPlacesOf(Part: Integer);
    { Whether a part can be put into what is open. It cannot when it would be inside of itself. }
    function CanPut(Part: Integer): Boolean;
    { Puts this part in the place of each selected group or component that is not locked, and
      tells how many there were }
    function ReplaceSelected(Part: Integer): Integer;
    procedure NamePart(Part: Integer; const Name: string);

    property Points[Index: Integer]: TVector3 read GetPoint;
    property Edges[Index: Integer]: TSketchEdge read GetEdge;
    property Faces[Index: Integer]: TSketchFace read GetFace;
    property Drawings[Index: Integer]: TSketchDrawing read GetDrawing;
    property Places[Index: Integer]: TSketchPlace read GetPlace;
    property Parts[Index: Integer]: TSketchPart read GetPart;
    property Guides[Index: Integer]: TSketchGuide read GetGuide;
    property Sizes[Index: Integer]: TSketchSize read GetSize;
    property NumGuides: Integer read GuideCount;
    property NumSizes: Integer read SizeCount;
    { They count from 1 }
    property Materials[Index: Integer]: TSketchMaterial read GetMaterial;
    property Tags[Index: Integer]: TSketchTag read GetTag;
    property UntaggedColor: LongWord read FState.UntaggedColor write SetUntaggedColor;
    property NumTags: Integer read TagCount;
    property TagFolders[Index: Integer]: TSketchTagFolder read GetTagFolder;
    property NumTagFolders: Integer read TagFolderCount;
    property Scenes[Index: Integer]: TSketchScene read GetScene;
    property NumScenes: Integer read SceneCount;
    { They can change at any time, without a step for Undo. }
    property Style: TSketchStyle read FState.View.Style write SetStyle;
    { The numbers of the section planes that cut }
    property Cutting: TArray<Integer> read FState.View.Cutting;
    property Shadows: TSketchShadows read FState.View.Shadows write SetShadows;
    property Camera: TSketchCamera read FState.View.Camera;
    property Units: TSketchUnits read FState.Units write SetUnits;
    property Tour: TTourStyle read FState.Tour write SetTour;
    { A name and what the model is for }
    property About: TSketchAbout read FState.About write SetAbout;
    property NumPlaces: Integer read PlaceCount;
    property NumParts: Integer read PartCount;
    property NumMaterials: Integer read MaterialCount;
    property NoFigure: Boolean read FState.NoFigure write SetNoFigure;
    { While it is on, nothing finds the selected parts at a place in the picture, for example
      when they go somewhere else. }
    property Overlooks: Boolean read FOverlooks write FOverlooks;
    { Where the axes are that the user draws along. They are at right angles, and each of X, Y
      and Z has the length 1. While a part is open they are its own ones, which SetAxes does
      not change. }
    property Axes: TPlace3 read GetAxes;
    { How many parts are open, one inside of the other }
    property NumOpen: Integer read OpenCount;
    property NumDrawings: Integer read DrawingCount;
    property Sections[Index: Integer]: TSketchSection read GetSection;
    property NumSections: Integer read SectionCount;
    property NumPoints: Integer read PointCount;
    property NumEdges: Integer read EdgeCount;
    property NumFaces: Integer read FaceCount;
    { Another number after every change, also of the selection }
    property Revision: Integer read FRevision;
    property Changing: Boolean read FChanging;
    { Another number whenever something else is in the model than what was there before }
    property Document: Integer read FDocument;
    { Another number for each state. Undo brings back the one from before. }
    property Changes: Integer read FState.Change;
  end;

{ Two directions in a plane that make a right-handed system with the normal }
procedure PlaneAxes(const Normal: TVector3; out U, V: TVector3); overload;
{ The same with other axes than those of the world }
procedure PlaneAxes(const Normal: TVector3; const Axes: TPlace3; out U, V: TVector3); overload;
{ Three directions at right angles, close to those of a place }
function SquarePlace(const Place: TPlace3): TPlace3;
{ The side that a new face shows: up, or else along the axis that it looks at most }
function FrontOf(const Normal: TVector3): TVector3;
{ For a face without a map: the picture begins at the origin and is level. On the back one sees
  the same from behind, as in SketchUp. }
function PlainMap(const Normal: TVector3; const Material: TSketchMaterial): TTextureMap;
{ The map of something that is moved. Back is the way back from there. }
function MovedMap(const Map: TTextureMap; const Back: TPlace3): TTextureMap;
{ Which faces have an edge in an outline, for all edges }
function FacesOfEdges(const Content: TSketchContent): TIndexLists;
{ Three points for each triangle, as indexes of points }
function CutFace(const Content: TSketchContent; Face: Integer): TIndexes;
{ The nearest face that is not hidden, or -1. The direction can have any length, in which
  Distance is measured then. What is closer than Start does not count. With
  Through hidden faces do. }
function ContentFaceAt(const Content: TSketchContent; const Ray: TRay3;
  out Distance: Double; Start: Double = 0; Through: Boolean = False): Integer;
function ContentBox(const Content: TSketchContent): TBox3;
{ The same things at another place }
function MovedContent(const Content: TSketchContent; const Place: TPlace3): TSketchContent;
function SameMaterial(const A, B: TSketchMaterial): Boolean;
{ Every hatch that something in the model has, or one of its styles, once }
function HatchesOf(const State: TSketchState): TSketchHatches;
{ For another tag: the one of the usual colors that the fewest tags have }
function NextTagColor(const State: TSketchState): LongWord;
{ The circle through three points. False when they are in one line. }
function CircleThrough(const A, B, C: TVector3; out Center, Normal: TVector3): Boolean;
{ A ray as it looks from inside of something that is placed. False when that is flat. }
function RayInside(const Ray: TRay3; const Place: TPlace3; out Inside: TRay3): Boolean;

const
  { The color of what has no tag, unless the user chooses another }
  UsualUntagged = LongWord($5454FF);
  { Of dimensions and labels }
  SizeInk = LongWord($242120);
  NoPaint: TFacePaint = (Front: 0; Back: 0; FrontMap: nil; BackMap: nil; Tag: 0; Off: False;
    NoCast: False; NoReceive: False);

implementation

const
  { How far a point can be from a plane that it belongs to }
  SamePlane = 0.005;
  SameDirection = 1e-7;
  MaxUndo = 100;
  { So many points, edges and faces can be remembered for Undo, but never less than ten steps }
  UndoRoom = 8000000;

type
  TFlatPoint = record
    X, Y: Double;
  end;
  TFlatPoints = array of TFlatPoint;
  TMarks = TArray<Boolean>;

procedure Append(var List: TIndexes; Value: Integer);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := Value;
end;

function Has(const List: TIndexes; Value: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(List) do
    if List[I] = Value then Exit(True);
  Result := False;
end;

procedure PlaneAxes(const Normal: TVector3; out U, V: TVector3);
begin
  { Level where that is possible }
  if (Abs(Normal.X) < 1e-9) and (Abs(Normal.Y) < 1e-9) then
    U := Vector3(1, 0, 0)
  else
    U := Normalize3(Cross3(Vector3(0, 0, 1), Normal));
  V := Normalize3(Cross3(Normal, U));
end;

procedure PlaneAxes(const Normal: TVector3; const Axes: TPlace3; out U, V: TVector3);
begin
  U := Cross3(Axes.Z, Normal);
  if Length3(U) < 1e-9 then
    U := Axes.X
  else
    U := Normalize3(U);
  V := Normalize3(Cross3(Normal, U));
end;

function FrontOf(const Normal: TVector3): TVector3;
var
  Side: Double;
begin
  if Abs(Normal.Z) > 1e-6 then
    Side := Normal.Z
  else if Abs(Normal.Y) > 1e-6 then
    Side := -Normal.Y
  else
    Side := Normal.X;
  if Side < 0 then
    Result := Scale3(Normal, -1)
  else
    Result := Normal;
end;

function Reversed(const Loops: TLoops): TLoops;
var
  I, J, N: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Loops));
  for I := 0 to High(Loops) do
  begin
    N := Length(Loops[I]);
    SetLength(Result[I], N);
    for J := 0 to N - 1 do
      Result[I][J] := Loops[I][N - 1 - J];
  end;
end;

{ Flat outlines }

function Turn(const A, B, C: TFlatPoint): Double;
begin
  Result := (B.X - A.X) * (C.Y - A.Y) - (B.Y - A.Y) * (C.X - A.X);
end;

function FlatArea(const P: TFlatPoints): Double;
var
  I, J: Integer;
begin
  Result := 0;
  J := High(P);
  for I := 0 to High(P) do
  begin
    Result := Result + P[J].X * P[I].Y - P[I].X * P[J].Y;
    J := I;
  end;
  Result := Result / 2;
end;

function IsPainted(const Paint: TFacePaint): Boolean;
begin
  Result := (Paint.Front <> 0) or (Paint.Back <> 0);
end;

{ What a wall takes over from the face that it grows out of }
function WallPaint(const Paint: TFacePaint): TFacePaint;
begin
  Result := Default(TFacePaint);
  Result.Front := Paint.Front;
  Result.Back := Paint.Back;
end;

function IsInside(const P: TFlatPoint; const Outline: TFlatPoints): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  J := High(Outline);
  for I := 0 to High(Outline) do
  begin
    if ((Outline[I].Y > P.Y) <> (Outline[J].Y > P.Y)) and
      (P.X < (Outline[J].X - Outline[I].X) * (P.Y - Outline[I].Y) /
      (Outline[J].Y - Outline[I].Y) + Outline[I].X) then
      Result := not Result;
    J := I;
  end;
end;

{ Cuts an outline with holes into triangles. The outline goes against the clock and the
  holes with it. Corners has the numbers that Triangles gets. }
function CutTriangles(const Outline: array of TFlatPoints;
  const Corners: TLoops): TIndexes;
const
  Reaches: array[0..1] of Double = (1e-5, -1e-5);
var
  P: TFlatPoints;
  Names: TIndexes;

  { Makes a hole a part of the outline, by a bridge from its right end to a corner that is
    seen from there }
  procedure Join(Index: Integer);
  var
    Hole: TFlatPoints;
    M: TFlatPoint;
    Tried: TMarks;
    NewP: TFlatPoints;
    NewNames: TIndexes;
    I, J, First, Best, N: Integer;
    Size, Shortest: Double;

    function Same(const A, B: TFlatPoint): Boolean;
    begin
      Result := (A.X = B.X) and (A.Y = B.Y);
    end;

    { Whether the way from M to Q meets a side of an outline }
    function Meets(const Q: TFlatPoint; const Sides: TFlatPoints): Boolean;
    var
      K, L: Integer;
      S1, S2, T1, T2: Double;
    begin
      L := High(Sides);
      for K := 0 to High(Sides) do
      begin
        if not Same(Sides[K], M) and not Same(Sides[K], Q) then
        begin
          T1 := (Sides[K].X - M.X) * (Q.X - M.X) + (Sides[K].Y - M.Y) * (Q.Y - M.Y);
          if (T1 > 0) and (T1 < Sqr(Q.X - M.X) + Sqr(Q.Y - M.Y)) and
            (Abs(Turn(M, Q, Sides[K])) <= SamePoint * Sqrt(Shortest)) then Exit(True);
          if not Same(Sides[L], M) and not Same(Sides[L], Q) then
          begin
            S1 := Turn(M, Q, Sides[K]);
            S2 := Turn(M, Q, Sides[L]);
            T1 := Turn(Sides[K], Sides[L], M);
            T2 := Turn(Sides[K], Sides[L], Q);
            if ((S1 > 0) <> (S2 > 0)) and ((T1 > 0) <> (T2 > 0)) then Exit(True);
          end;
        end;
        L := K;
      end;
      Result := False;
    end;

    { Whether M is within the angle of a corner of P }
    function Faces(Corner: Integer): Boolean;
    var
      Before, After: TFlatPoint;
      Left1, Left2: Boolean;
    begin
      Before := P[(Corner + Length(P) - 1) mod Length(P)];
      After := P[(Corner + 1) mod Length(P)];
      Left1 := Turn(Before, P[Corner], M) > 0;
      Left2 := Turn(P[Corner], After, M) > 0;
      if Turn(Before, P[Corner], After) > 0 then
        Result := Left1 and Left2
      else
        Result := Left1 or Left2;
    end;

    function IsSeen(Corner: Integer): Boolean;
    var
      K: Integer;
    begin
      Result := False;
      if not Faces(Corner) or Meets(P[Corner], P) then Exit;
      for K := 1 to High(Outline) do
        if Meets(P[Corner], Outline[K]) then Exit;
      Result := True;
    end;

    procedure Put(const Q: TFlatPoint; Name: Integer);
    begin
      NewP[N] := Q;
      NewNames[N] := Name;
      Inc(N);
    end;

  begin
    Hole := Outline[Index];
    First := 0;
    for I := 1 to High(Hole) do
      if Hole[I].X > Hole[First].X then First := I;
    M := Hole[First];
    Tried := nil;
    SetLength(Tried, Length(P));
    repeat
      Best := -1;
      Shortest := MaxDouble;
      for I := 0 to High(P) do
      begin
        if Tried[I] or (P[I].X < M.X) then Continue;
        Size := Sqr(P[I].X - M.X) + Sqr(P[I].Y - M.Y);
        if Size >= Shortest then Continue;
        Shortest := Size;
        Best := I;
      end;
      if Best < 0 then Exit;
      Tried[Best] := True;
    until IsSeen(Best);
    NewP := nil;
    NewNames := nil;
    SetLength(NewP, Length(P) + Length(Hole) + 2);
    SetLength(NewNames, Length(NewP));
    N := 0;
    for I := 0 to Best do
      Put(P[I], Names[I]);
    for I := 0 to Length(Hole) do
    begin
      J := (First + I) mod Length(Hole);
      Put(Hole[J], Corners[Index][J]);
    end;
    for I := Best to High(P) do
      Put(P[I], Names[I]);
    P := NewP;
    Names := NewNames;
  end;

  { No other corner can be in an ear. Reach tells what counts as in it: with more than zero
    also what is so far outside, and with less only what is so far inside. }
  function IsEar(A, B, C: Integer; Reach: Double): Boolean;
  var
    I: Integer;
    AtAB, AtBC, AtCA: Double;

    function Same(const Q: TFlatPoint; K: Integer): Boolean;
    begin
      Result := (Q.X = P[K].X) and (Q.Y = P[K].Y);
    end;

  begin
    if Turn(P[A], P[B], P[C]) <= 1e-12 then Exit(False);
    AtAB := -Reach * Hypot(P[B].X - P[A].X, P[B].Y - P[A].Y);
    AtBC := -Reach * Hypot(P[C].X - P[B].X, P[C].Y - P[B].Y);
    AtCA := -Reach * Hypot(P[A].X - P[C].X, P[A].Y - P[C].Y);
    for I := 0 to High(P) do
    begin
      if (I = A) or (I = B) or (I = C) or Same(P[I], A) or Same(P[I], B) or Same(P[I], C) then
        Continue;
      if (Turn(P[A], P[B], P[I]) >= AtAB) and (Turn(P[B], P[C], P[I]) >= AtBC) and
        (Turn(P[C], P[A], P[I]) >= AtCA) then Exit(False);
    end;
    Result := True;
  end;

  procedure Remove(Index: Integer);
  var
    I: Integer;
  begin
    for I := Index to High(P) - 1 do
    begin
      P[I] := P[I + 1];
      Names[I] := Names[I + 1];
    end;
    SetLength(P, Length(P) - 1);
    SetLength(Names, Length(P));
  end;

var
  Order: TIndexes;
  Rights: array of Double;
  I, J, N, Swap, Count: Integer;
  Found: Boolean;
begin
  Result := nil;
  if Length(Outline) = 0 then Exit;
  P := System.Copy(Outline[0]);
  Names := System.Copy(Corners[0]);
  { Holes further to the right come first, so that bridges do not cross. }
  Order := nil;
  Rights := nil;
  SetLength(Rights, Length(Outline));
  for I := 1 to High(Outline) do
  begin
    Append(Order, I);
    Rights[I] := -MaxDouble;
    for J := 0 to High(Outline[I]) do
      Rights[I] := Max(Rights[I], Outline[I][J].X);
  end;
  for I := 1 to High(Order) do
    for J := I downto 1 do
      if Rights[Order[J]] > Rights[Order[J - 1]] then
      begin
        Swap := Order[J];
        Order[J] := Order[J - 1];
        Order[J - 1] := Swap;
      end;
  for I := 0 to High(Order) do
    Join(Order[I]);

  Count := 0;
  SetLength(Result, Max(0, Length(P) - 2) * 3);
  while Length(P) > 2 do
  begin
    Found := False;
    N := Length(P);
    { A corner can lie on the line that would cut an ear off. Such an ear comes last. }
    for I := 0 to N * 2 - 1 do
      if IsEar((I + N - 1) mod N, I mod N, (I + 1) mod N, Reaches[I div N]) then
      begin
        Result[Count] := Names[(I + N - 1) mod N];
        Result[Count + 1] := Names[I mod N];
        Result[Count + 2] := Names[(I + 1) mod N];
        Inc(Count, 3);
        Remove(I mod N);
        Found := True;
        Break;
      end;
    if Found then Continue;
    { Only corners without an angle are left, or the outline crosses itself. }
    J := 0;
    for I := 0 to N - 1 do
      if Abs(Turn(P[(I + N - 1) mod N], P[I], P[(I + 1) mod N])) <
        Abs(Turn(P[(J + N - 1) mod N], P[J], P[(J + 1) mod N])) then J := I;
    Remove(J);
  end;
  SetLength(Result, Count);
end;

{ Materials }

function PlainMap(const Normal: TVector3; const Material: TSketchMaterial): TTextureMap;
var
  U, V: TVector3;
begin
  if Sqrt(Sqr(Normal.X) + Sqr(Normal.Y)) < 1e-3 then
  begin
    U := Vector3(1, 0, 0);
    if Normal.Z < 0 then U.X := -1;
    V := Vector3(0, 1, 0);
  end
  else
    PlaneAxes(Normal, U, V);
  U := Scale3(U, 1 / Max(Material.Width, 1e-6));
  V := Scale3(V, 1 / Max(Material.Height, 1e-6));
  Result := TTextureMap.Create(U.X, U.Y, U.Z, 0, V.X, V.Y, V.Z, 0, 0, 0, 0, 1);
end;

function SameNumbers(const A, B: TTextureMap): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  for I := 0 to High(A) do
    Result := Result and (Abs(A[I] - B[I]) <= 1e-9 * (1 + Abs(A[I])));
end;

{ Whether nothing in the map changes across the plane with this normal }
function LiesOn(const Map: TTextureMap; const Normal: TVector3): Boolean;
var
  I: Integer;
  Row: TVector3;
begin
  Result := True;
  for I := 0 to Length(Map) div 4 - 1 do
  begin
    Row := Vector3(Map[I * 4], Map[I * 4 + 1], Map[I * 4 + 2]);
    Result := Result and (Abs(Dot3(Row, Normal)) <= 1e-4 * Length3(Row));
  end;
end;

function MovedMap(const Map: TTextureMap; const Back: TPlace3): TTextureMap;
var
  I: Integer;
  Row: TVector3;
begin
  Result := nil;
  if Map = nil then Exit;
  SetLength(Result, 12);
  for I := 0 to 2 do
  begin
    Row := Vector3(Map[I * 4], Map[I * 4 + 1], Map[I * 4 + 2]);
    Result[I * 4] := Dot3(Row, Back.X);
    Result[I * 4 + 1] := Dot3(Row, Back.Y);
    Result[I * 4 + 2] := Dot3(Row, Back.Z);
    Result[I * 4 + 3] := Dot3(Row, Back.Origin) + Map[I * 4 + 3];
  end;
end;

{ What is inside of a part }

function RayInside(const Ray: TRay3; const Place: TPlace3; out Inside: TRay3): Boolean;
var
  Back: TPlace3;
begin
  Result := InvertPlace(Place, Back);
  Inside.Origin := PlacePoint(Back, Ray.Origin);
  Inside.Direction := PlaceVector(Back, Ray.Direction);
  Inside.Ahead := PlaceVector(Back, Ray.Ahead);
end;

function ContentBox(const Content: TSketchContent): TBox3;
var
  I: Integer;
begin
  Result.Clear;
  for I := 0 to High(Content.Points) do
    Result.Include(Content.Points[I]);
end;

function CutFace(const Content: TSketchContent; Face: Integer): TIndexes;
var
  Flat: array of TFlatPoints;
  U, V: TVector3;
  I, J: Integer;
begin
  with Content.Faces[Face] do
  begin
    if (Length(Loops) = 1) and (Length(Loops[0]) = 3) then
      Exit(System.Copy(Loops[0]));
    PlaneAxes(Normal, U, V);
    Flat := nil;
    SetLength(Flat, Length(Loops));
    for I := 0 to High(Flat) do
    begin
      SetLength(Flat[I], Length(Loops[I]));
      for J := 0 to High(Flat[I]) do
      begin
        Flat[I][J].X := Dot3(Content.Points[Loops[I][J]], U);
        Flat[I][J].Y := Dot3(Content.Points[Loops[I][J]], V);
      end;
    end;
    Result := CutTriangles(Flat, Loops);
  end;
end;

function ContentFaceAt(const Content: TSketchContent; const Ray: TRay3;
  out Distance: Double; Start: Double; Through: Boolean): Integer;
var
  I, J, K: Integer;
  Way, X, Y, X1, Y1, X2, Y2: Double;
  U, V, P: TVector3;
  Inside, InLoop: Boolean;
begin
  Result := -1;
  Distance := 0;
  for I := 0 to High(Content.Faces) do
    with Content.Faces[I] do
    begin
      if Dead or (Hidden and not Through) or Paint.Off then Continue;
      if not RayMeetsPlane(Ray, Content.Points[Loops[0][0]], Normal, Way) then Continue;
      if (Way < Start) or ((Result >= 0) and (Way >= Distance)) then Continue;
      P := PointOnRay(Ray, Way);
      PlaneAxes(Normal, U, V);
      X := Dot3(P, U);
      Y := Dot3(P, V);
      Inside := False;
      for J := 0 to High(Loops) do
      begin
        InLoop := False;
        K := Loops[J][High(Loops[J])];
        X1 := Dot3(Content.Points[K], U);
        Y1 := Dot3(Content.Points[K], V);
        for K := 0 to High(Loops[J]) do
        begin
          X2 := Dot3(Content.Points[Loops[J][K]], U);
          Y2 := Dot3(Content.Points[Loops[J][K]], V);
          if ((Y2 > Y) <> (Y1 > Y)) and (X < (X1 - X2) * (Y - Y2) / (Y1 - Y2) + X2) then
            InLoop := not InLoop;
          X1 := X2;
          Y1 := Y2;
        end;
        if J = 0 then
        begin
          Inside := InLoop;
          if not Inside then Break;
        end
        else if InLoop then
          Inside := False;
      end;
      if not Inside then Continue;
      Result := I;
      Distance := Way;
    end;
end;

function FacesOfEdges(const Content: TSketchContent): TIndexLists;
var
  { The edges at each point, one point after the other }
  First, Next, AtPoint: TIndexes;
  I, J, K, L, P, Q, Edge: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Content.Edges));
  First := nil;
  AtPoint := nil;
  SetLength(First, Length(Content.Points) + 1);
  SetLength(AtPoint, Length(Content.Edges) * 2);
  for I := 0 to High(Content.Edges) do
  begin
    Inc(First[Content.Edges[I].A + 1]);
    Inc(First[Content.Edges[I].B + 1]);
  end;
  for I := 1 to High(First) do
    Inc(First[I], First[I - 1]);
  Next := System.Copy(First);
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
    begin
      AtPoint[Next[A]] := I;
      Inc(Next[A]);
      AtPoint[Next[B]] := I;
      Inc(Next[B]);
    end;
  for I := 0 to High(Content.Faces) do
  begin
    if Content.Faces[I].Dead then Continue;
    for J := 0 to High(Content.Faces[I].Loops) do
    begin
      P := Content.Faces[I].Loops[J][High(Content.Faces[I].Loops[J])];
      for K := 0 to High(Content.Faces[I].Loops[J]) do
      begin
        Q := Content.Faces[I].Loops[J][K];
        for L := First[P] to First[P + 1] - 1 do
        begin
          Edge := AtPoint[L];
          if Content.Edges[Edge].Dead or
            (Content.Edges[Edge].A + Content.Edges[Edge].B - P <> Q) then Continue;
          if (Result[Edge] = nil) or (Result[Edge][High(Result[Edge])] <> I) then
            Append(Result[Edge], I);
        end;
        P := Q;
      end;
    end;
  end;
end;

{ The same things at another place }
function MovedContent(const Content: TSketchContent; const Place: TPlace3): TSketchContent;
var
  Back: TPlace3;
  Mirrored: Boolean;
  I: Integer;
begin
  Mirrored := PlaceSize(Place) < 0;
  InvertPlace(Place, Back);
  Result.Points := System.Copy(Content.Points);
  Result.Edges := System.Copy(Content.Edges);
  Result.Faces := System.Copy(Content.Faces);
  Result.Places := System.Copy(Content.Places);
  Result.Guides := nil;
  SetLength(Result.Guides, Length(Content.Guides));
  for I := 0 to High(Result.Guides) do
  begin
    Result.Guides[I] := MovedGuide(Content.Guides[I], Place);
    Result.Guides[I].Selected := False;
  end;
  Result.Sizes := nil;
  SetLength(Result.Sizes, Length(Content.Sizes));
  for I := 0 to High(Result.Sizes) do
  begin
    Result.Sizes[I] := MovedSize(Content.Sizes[I], Place);
    Result.Sizes[I].Selected := False;
  end;
  Result.Sections := System.Copy(Content.Sections);
  for I := 0 to High(Result.Sections) do
    with Result.Sections[I] do
    begin
      Origin := PlacePoint(Place, Origin);
      Normal := PlaceNormal(Place, Normal);
      Selected := False;
    end;
  for I := 0 to High(Result.Points) do
    Result.Points[I] := PlacePoint(Place, Result.Points[I]);
  for I := 0 to High(Result.Edges) do
    Result.Edges[I].Selected := False;
  for I := 0 to High(Result.Faces) do
    with Result.Faces[I] do
    begin
      Selected := False;
      Normal := PlaceNormal(Place, Normal);
      if Mirrored then
        Loops := Reversed(Loops);
      Paint.FrontMap := MovedMap(Paint.FrontMap, Back);
      Paint.BackMap := MovedMap(Paint.BackMap, Back);
    end;
  for I := 0 to High(Result.Places) do
  begin
    Result.Places[I].Selected := False;
    Result.Places[I].Place := PlaceInside(Place, Result.Places[I].Place);
  end;
end;

function ContentOf(const State: TSketchState): TSketchContent;
begin
  Result.Points := State.Points;
  Result.Edges := State.Edges;
  Result.Faces := State.Faces;
  Result.Places := State.Places;
  Result.Guides := State.Guides;
  Result.Sizes := State.Sizes;
  Result.Sections := State.Sections;
end;

function TSketchModel.IsShown(const Place: TSketchPlace): Boolean;
begin
  Result := not (Place.Dead or Place.Off or (Place.Hidden and not
    FState.View.Style.HiddenObjects) or (FOverlooks and Place.Selected));
end;

function TSketchModel.IsSeen(Hidden: Boolean): Boolean;
begin
  Result := not Hidden or FState.View.Style.HiddenEdges;
end;

function SameBytes(const A, B: TBytes): Boolean;
begin
  Result := (Pointer(A) = Pointer(B)) or (Length(A) = Length(B)) and
    CompareMem(Pointer(A), Pointer(B), Length(A));
end;

function SameMaterial(const A, B: TSketchMaterial): Boolean;
begin
  Result := (A.Name = B.Name) and (A.Color = B.Color) and (A.Opacity = B.Opacity) and
    SameBytes(A.Image, B.Image) and (A.Width = B.Width) and
    (A.Height = B.Height) and (A.Recolor = B.Recolor) and (A.Average = B.Average) and
    (A.Metal = B.Metal) and (A.Rough = B.Rough) and SameHatches(A.Hatch, B.Hatch);
end;

function HatchesOf(const State: TSketchState): TSketchHatches;
var
  Last: Pointer;

  procedure Add(const Hatch: TSketchHatches);
  var
    I: Integer;
  begin
    { Many copies have the same one. }
    if (Hatch = nil) or (Pointer(Hatch) = Last) then Exit;
    Last := Pointer(Hatch);
    for I := 0 to High(Result) do
      if SameHatch(Result[I], Hatch[0]) then Exit;
    Result := Result + [Hatch[0]];
  end;

  procedure AddInside(const Places: TSketchPlaces; const Sections: TSketchSections);
  var
    I: Integer;
  begin
    for I := 0 to High(Places) do
      if not Places[I].Dead then Add(Places[I].Hatch);
    for I := 0 to High(Sections) do
      if not Sections[I].Dead then Add(Sections[I].Hatch);
  end;

var
  I: Integer;
begin
  Result := nil;
  Last := nil;
  for I := 0 to High(State.Materials) do
    Add(State.Materials[I].Hatch);
  AddInside(State.Places, State.Sections);
  for I := 0 to High(State.Open) do
    AddInside(State.Open[I].Outer.Places, State.Open[I].Outer.Sections);
  for I := 0 to High(State.Parts) do
    AddInside(State.Parts[I].Content.Places, State.Parts[I].Content.Sections);
  Add(State.View.Style.Hatch);
  for I := 0 to High(State.Scenes) do
    Add(State.Scenes[I].View.Style.Hatch);
end;

{ The name for the material at Index, with a number when another one has it already }
function FreeName(const Materials: TSketchMaterials; Index: Integer; const Name: string): string;
var
  I, N: Integer;
  Base: string;
begin
  Base := Trim(Name);
  if Base = '' then Base := '재질';
  Result := Base;
  N := 1;
  I := 0;
  while I <= High(Materials) do
    if (I <> Index) and (Materials[I].Name = Result) then
    begin
      Inc(N);
      Result := Format('%s #%d', [Base, N]);
      I := 0;
    end
    else
      Inc(I);
end;

{ The numbers from 1 to Count without one of them, which becomes 0 }
function Without(Count, Index: Integer): TIndexes;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Count + 1);
  for I := 1 to Count do
    if I < Index then
      Result[I] := I
    else if I > Index then
      Result[I] := I - 1;
end;

function StretchedMap(const Map: TTextureMap; Across, Up: Double): TTextureMap;
var
  I: Integer;
begin
  Result := System.Copy(Map);
  if Result = nil then Exit;
  for I := 0 to 3 do
  begin
    Result[I] := Result[I] / Across;
    Result[I + 4] := Result[I + 4] / Up;
  end;
end;

{ TSketchModel }

function TSketchModel.PartCount: Integer;
begin
  Result := Length(FState.Parts);
end;

function TSketchModel.PlaceCount: Integer;
begin
  Result := Length(FState.Places);
end;

function TSketchModel.MaterialCount: Integer;
begin
  Result := Length(FState.Materials);
end;

function TSketchModel.OpenCount: Integer;
begin
  Result := Length(FState.Open);
end;

function TSketchModel.GetPart(Index: Integer): TSketchPart;
begin
  Result := FState.Parts[Index];
end;

function TSketchModel.GetPlace(Index: Integer): TSketchPlace;
begin
  Result := FState.Places[Index];
end;

function TSketchModel.GetMaterial(Index: Integer): TSketchMaterial;
begin
  Result := FState.Materials[Index - 1];
end;

function TSketchModel.Content: TSketchContent;
begin
  Result := ContentOf(FState);
end;

function TSketchModel.OpenPartAt(Level: Integer): TOpenPart;
begin
  Result := FState.Open[Level];
end;

function TSketchModel.PointCount: Integer;
begin
  Result := Length(FState.Points);
end;

function TSketchModel.EdgeCount: Integer;
begin
  Result := Length(FState.Edges);
end;

function TSketchModel.FaceCount: Integer;
begin
  Result := Length(FState.Faces);
end;

function TSketchModel.GetPoint(Index: Integer): TVector3;
begin
  Result := FState.Points[Index];
end;

function TSketchModel.GetEdge(Index: Integer): TSketchEdge;
begin
  Result := FState.Edges[Index];
end;

function TSketchModel.GetFace(Index: Integer): TSketchFace;
begin
  Result := FState.Faces[Index];
end;

function CopyState(const State: TSketchState): TSketchState;
begin
  Result.Points := System.Copy(State.Points);
  Result.Edges := System.Copy(State.Edges);
  Result.Faces := System.Copy(State.Faces);
  Result.Places := System.Copy(State.Places);
  Result.Guides := System.Copy(State.Guides);
  Result.Sizes := System.Copy(State.Sizes);
  Result.Open := System.Copy(State.Open);
  Result.Parts := System.Copy(State.Parts);
  Result.Materials := System.Copy(State.Materials);
  Result.Tags := System.Copy(State.Tags);
  Result.TagFolders := System.Copy(State.TagFolders);
  Result.UntaggedColor := State.UntaggedColor;
  Result.Scenes := System.Copy(State.Scenes);
  Result.View := State.View;
  Result.Drawings := System.Copy(State.Drawings);
  Result.Sections := System.Copy(State.Sections);
  Result.LastSection := State.LastSection;
  Result.LastScene := State.LastScene;
  Result.Units := State.Units;
  Result.Tour := State.Tour;
  Result.About := State.About;
  Result.LastCurve := State.LastCurve;
  Result.NoFigure := State.NoFigure;
  Result.Axes := State.Axes;
  Result.Picked := State.Picked;
  Result.Change := State.Change;
end;

function FolderIsOff(const State: TSketchState; Folder: Integer): Boolean;
begin
  while Folder > 0 do
  begin
    if State.TagFolders[Folder - 1].Hidden then Exit(True);
    Folder := State.TagFolders[Folder - 1].Folder;
  end;
  Result := False;
end;

function TagIsOff(const State: TSketchState; Tag: Integer): Boolean;
begin
  Result := State.Tags[Tag - 1].Hidden or FolderIsOff(State, State.Tags[Tag - 1].Folder);
end;

constructor TSketchModel.Create;
begin
  inherited Create;
  Clear;
end;

function TSketchModel.Copy: TSketchState;
begin
  Result := CopyState(FState);
end;

var
  LastDocument: Integer = 0;

procedure TSketchModel.Assign(const State: TSketchState);
var
  I: Integer;
begin
  if FChanging then
    raise ESketchError.Create('The model is being changed.');
  FState := CopyState(State);
  Inc(LastDocument);
  FDocument := LastDocument;
  for I := 0 to MaterialCount - 1 do
    FState.Materials[I].Name := FreeName(FState.Materials, I, FState.Materials[I].Name);
  ChangeContents(Default(TContentChange));
  for I := 0 to PartCount - 1 do
  begin
    Inc(FLastChange);
    FState.Parts[I].Version := FLastChange;
    FState.Parts[I].Box := ContentBox(FState.Parts[I].Content);
  end;
  Inc(FLastChange);
  FState.Change := FLastChange;
  FUndo := nil;
  FRedo := nil;
  Inc(FRevision);
end;

{ FLastChange and FRevision only go up, so that no number stands for something in two models. }
procedure TSketchModel.Exchange(Memory: TSketchMemory);
var
  State: TSketchState;
  States: TSketchStates;
  Number: Integer;
begin
  if FChanging then
    raise ESketchError.Create('The model is being changed.');
  State := FState;
  FState := Memory.FState;
  Memory.FState := State;
  States := FUndo;
  FUndo := Memory.FUndo;
  Memory.FUndo := States;
  States := FRedo;
  FRedo := Memory.FRedo;
  Memory.FRedo := States;
  Number := FDocument;
  FDocument := Memory.FDocument;
  Memory.FDocument := Number;
  FTouched := nil;
  FMoved := nil;
  Inc(FRevision);
  if FDocument = 0 then Clear;
end;

procedure TSketchModel.Clear;
var
  Empty: TSketchState;
begin
  Empty := Default(TSketchState);
  Empty.View := DefaultView;
  Empty.Units := Millimeters;
  Empty.Tour := DefaultTour;
  Empty.UntaggedColor := UsualUntagged;
  Assign(Empty);
end;

function TSketchMemory.Copy: TSketchState;
begin
  Result := CopyState(FState);
end;

procedure TSketchModel.BeginChange;
var
  Room: Integer;
begin
  if FChanging then
    raise ESketchError.Create('The model is being changed already.');
  Room := EnsureRange(UndoRoom div (PointCount + EdgeCount + FaceCount + 1), 10, MaxUndo);
  if Length(FUndo) >= Room then
    Delete(FUndo, 0, Length(FUndo) - Room + 1);
  SetLength(FUndo, Length(FUndo) + 1);
  FUndo[High(FUndo)] := CopyState(FState);
  FChanging := True;
  FTouched := nil;
end;

procedure TSketchModel.EndChange;
begin
  if not FChanging then Exit;
  Compact;
  StoreParts;
  Inc(FLastChange);
  FState.Change := FLastChange;
  FRedo := nil;
  FChanging := False;
  FTouched := nil;
  Inc(FRevision);
end;

procedure TSketchModel.ReplaceState(const State: TSketchState);
var
  View: TSketchView;
  Units: TSketchUnits;
  Tour: TTourStyle;
  About: TSketchAbout;
begin
  View := FState.View;
  Units := FState.Units;
  Tour := FState.Tour;
  About := FState.About;
  FState := State;
  FState.View := View;
  FState.Units := Units;
  FState.Tour := Tour;
  FState.About := About;
end;

procedure TSketchModel.RestartChange;
begin
  if not FChanging then Exit;
  ReplaceState(CopyState(FUndo[High(FUndo)]));
  FTouched := nil;
  Inc(FRevision);
end;

procedure TSketchModel.CancelChange;
begin
  if not FChanging then Exit;
  RestartChange;
  SetLength(FUndo, Length(FUndo) - 1);
  FChanging := False;
end;

function TSketchModel.CanUndo: Boolean;
begin
  Result := not FChanging and (Length(FUndo) > 0);
end;

function TSketchModel.CanRedo: Boolean;
begin
  Result := not FChanging and (Length(FRedo) > 0);
end;

procedure TSketchModel.Undo;
begin
  if not CanUndo then Exit;
  SetLength(FRedo, Length(FRedo) + 1);
  FRedo[High(FRedo)] := FState;
  ReplaceState(FUndo[High(FUndo)]);
  SetLength(FUndo, Length(FUndo) - 1);
  Inc(FRevision);
end;

procedure TSketchModel.Redo;
begin
  if not CanRedo then Exit;
  SetLength(FUndo, Length(FUndo) + 1);
  FUndo[High(FUndo)] := FState;
  ReplaceState(FRedo[High(FRedo)]);
  SetLength(FRedo, Length(FRedo) - 1);
  Inc(FRevision);
end;

procedure TSketchModel.MarkPicked;
begin
  FState.Picked := False;
  if CanUndo then
    FUndo[High(FUndo)].Picked := True;
end;

procedure TSketchModel.DropPicked;
begin
  if not FState.Picked then Exit;
  FState.Picked := False;
  SelectNone;
end;

{ Leaves out what is dead, and points that nothing needs any more }
procedure TSketchModel.Compact;
var
  Places: TIndexes;
  Used: array of Boolean;
  I, J, K, N: Integer;
  Loops: TLoops;
  Beside: TIndexLists;
begin
  N := 0;
  for I := 0 to PlaceCount - 1 do
    if not FState.Places[I].Dead then
    begin
      FState.Places[N] := FState.Places[I];
      Inc(N);
    end;
  SetLength(FState.Places, N);
  N := 0;
  for I := 0 to GuideCount - 1 do
    if not FState.Guides[I].Dead then
    begin
      FState.Guides[N] := FState.Guides[I];
      Inc(N);
    end;
  SetLength(FState.Guides, N);
  N := 0;
  for I := 0 to SizeCount - 1 do
    if not FState.Sizes[I].Dead then
    begin
      FState.Sizes[N] := FState.Sizes[I];
      Inc(N);
    end;
  SetLength(FState.Sizes, N);
  N := 0;
  for I := 0 to SectionCount - 1 do
    if not FState.Sections[I].Dead then
    begin
      FState.Sections[N] := FState.Sections[I];
      Inc(N);
    end;
  SetLength(FState.Sections, N);
  { Without a face beside it a soft edge would be there, but never seen. }
  Beside := AllFacesAt;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and FState.Edges[I].Soft and (Beside[I] = nil) then
      FState.Edges[I].Dead := True;
  Used := nil;
  SetLength(Used, PointCount);
  N := 0;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead then
    begin
      Used[FState.Edges[I].A] := True;
      Used[FState.Edges[I].B] := True;
      FState.Edges[N] := FState.Edges[I];
      Inc(N);
    end;
  SetLength(FState.Edges, N);
  Places := nil;
  SetLength(Places, PointCount);
  N := 0;
  for I := 0 to PointCount - 1 do
  begin
    Places[I] := -1;
    if not Used[I] then Continue;
    Places[I] := N;
    FState.Points[N] := FState.Points[I];
    Inc(N);
  end;
  SetLength(FState.Points, N);
  for I := 0 to EdgeCount - 1 do
  begin
    FState.Edges[I].A := Places[FState.Edges[I].A];
    FState.Edges[I].B := Places[FState.Edges[I].B];
  end;
  N := 0;
  for I := 0 to FaceCount - 1 do
  begin
    if FState.Faces[I].Dead then Continue;
    Loops := nil;
    SetLength(Loops, Length(FState.Faces[I].Loops));
    for J := 0 to High(Loops) do
    begin
      SetLength(Loops[J], Length(FState.Faces[I].Loops[J]));
      for K := 0 to High(Loops[J]) do
        Loops[J][K] := Places[FState.Faces[I].Loops[J][K]];
    end;
    FState.Faces[N] := FState.Faces[I];
    FState.Faces[N].Loops := Loops;
    Inc(N);
  end;
  SetLength(FState.Faces, N);
end;

function TSketchModel.EdgeBetween(A, B: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and (((FState.Edges[I].A = A) and (FState.Edges[I].B = B)) or
      ((FState.Edges[I].A = B) and (FState.Edges[I].B = A))) then Exit(I);
  Result := -1;
end;

function TSketchModel.FacesAt(Edge: Integer): TIndexes;
var
  I, J, K, A, B, P, Q: Integer;
begin
  Result := nil;
  A := FState.Edges[Edge].A;
  B := FState.Edges[Edge].B;
  for I := 0 to FaceCount - 1 do
  begin
    if FState.Faces[I].Dead then Continue;
    for J := 0 to High(FState.Faces[I].Loops) do
    begin
      P := FState.Faces[I].Loops[J][High(FState.Faces[I].Loops[J])];
      for K := 0 to High(FState.Faces[I].Loops[J]) do
      begin
        Q := FState.Faces[I].Loops[J][K];
        if ((P = A) and (Q = B)) or ((P = B) and (Q = A)) then
        begin
          if not Has(Result, I) then
            Append(Result, I);
          Break;
        end;
        P := Q;
      end;
    end;
  end;
end;

function TSketchModel.AllFacesAt: TIndexLists;
begin
  Result := FacesOfEdges(ContentOf(FState));
end;

function TSketchModel.AllSurfaces: TIndexes;
var
  Firsts: TIndexes;
  Around: TIndexLists;
  I, J, First, A, B: Integer;

  function FirstOf(Face: Integer): Integer;
  begin
    while Firsts[Face] <> Face do
    begin
      Firsts[Face] := Firsts[Firsts[Face]];
      Face := Firsts[Face];
    end;
    Result := Face;
  end;

begin
  Firsts := nil;
  SetLength(Firsts, FaceCount);
  for I := 0 to High(Firsts) do
    Firsts[I] := I;
  Around := AllFacesAt;
  for I := 0 to EdgeCount - 1 do
  begin
    if not FState.Edges[I].Soft then Continue;
    First := -1;
    for J := 0 to High(Around[I]) do
    begin
      if FState.Faces[Around[I][J]].Hidden or FState.Faces[Around[I][J]].Paint.Off then
        Continue;
      if First < 0 then
      begin
        First := Around[I][J];
        Continue;
      end;
      A := FirstOf(First);
      B := FirstOf(Around[I][J]);
      Firsts[Max(A, B)] := Min(A, B);
    end;
  end;
  for I := 0 to High(Firsts) do
    Firsts[I] := FirstOf(I);
  Result := Firsts;
end;

function TSketchModel.SurfaceOf(Face: Integer): TIndexes;
var
  Firsts: TIndexes;
  I: Integer;
begin
  Result := nil;
  Firsts := AllSurfaces;
  for I := 0 to High(Firsts) do
    if Firsts[I] = Firsts[Face] then Append(Result, I);
end;

function TSketchModel.FaceVectors(Face: Integer; Loop: Integer): TVectors;
var
  I: Integer;
begin
  Result := nil;
  with FState.Faces[Face] do
  begin
    SetLength(Result, Length(Loops[Loop]));
    for I := 0 to High(Result) do
      Result[I] := FState.Points[Loops[Loop][I]];
  end;
end;

function TSketchModel.Triangulate(Face: Integer): TIndexes;
begin
  Result := CutFace(ContentOf(FState), Face);
end;

function TSketchModel.FaceArea(Face: Integer): Double;
var
  T: TIndexes;
  I: Integer;
begin
  Result := 0;
  T := Triangulate(Face);
  for I := 0 to Length(T) div 3 - 1 do
    Result := Result + Length3(Cross3(
      Sub3(FState.Points[T[I * 3 + 1]], FState.Points[T[I * 3]]),
      Sub3(FState.Points[T[I * 3 + 2]], FState.Points[T[I * 3]]))) / 2;
end;

function TSketchModel.EdgeLength(Edge: Integer): Double;
begin
  Result := Length3(Sub3(FState.Points[FState.Edges[Edge].B],
    FState.Points[FState.Edges[Edge].A]));
end;

function TSketchModel.Volume: Double;
var
  T: TIndexes;
  I, F: Integer;
begin
  Result := 0;
  for F := 0 to FaceCount - 1 do
  begin
    if FState.Faces[F].Dead then Continue;
    T := Triangulate(F);
    for I := 0 to Length(T) div 3 - 1 do
      Result := Result + Dot3(FState.Points[T[I * 3]],
        Cross3(FState.Points[T[I * 3 + 1]], FState.Points[T[I * 3 + 2]])) / 6;
  end;
end;

procedure IncludeBox(var Box: TBox3; const More: TBox3);
begin
  if not More.Filled then Exit;
  Box.Include(More.Min);
  Box.Include(More.Max);
end;

function TSketchModel.Box: TBox3;
var
  I, J: Integer;
begin
  Result.Clear;
  for I := 0 to PointCount - 1 do
    Result.Include(FState.Points[I]);
  for I := 0 to PlaceCount - 1 do
    if IsShown(FState.Places[I]) then
      IncludeBox(Result, PlacedBox(I));
  for I := 0 to OpenCount - 1 do
    with FState.Open[I] do
    begin
      IncludeBox(Result, ContentBox(Outer));
      for J := 0 to High(Outer.Places) do
        if IsShown(Outer.Places[J]) and (J <> Index) then
          IncludeBox(Result, PlaceBox(Outer.Places[J].Place, PartBox(Outer.Places[J].Part)));
    end;
end;

function TSketchModel.FaceAt(const Ray: TRay3; out Distance: Double): Integer;
var
  Start, Stop: Double;
begin
  Distance := 0;
  if not CutRay(Ray, OpenCount, Start, Stop) then Exit(-1);
  Result := ContentFaceAt(ContentOf(FState), Ray, Distance, Start, IsSeen(True));
  if Distance > Stop then Result := -1;
end;

{ Points and edges }

procedure TSketchModel.SplitEdge(Edge, Point: Integer);
var
  Old: TSketchEdge;
  I, J, K, N, P, Q: Integer;
  Loops: TLoops;
  Loop: TIndexes;
  Changed: Boolean;
begin
  Old := FState.Edges[Edge];
  if (Point = Old.A) or (Point = Old.B) then Exit;
  FState.Edges[Edge].B := Point;
  N := NewEdge(Point, Old.B, Old.Curve, Old.Soft);
  FState.Edges[N].Smooth := Old.Smooth;
  FState.Edges[N].Hidden := Old.Hidden;
  FState.Edges[N].HiddenIn := Old.HiddenIn;
  FState.Edges[N].Tag := Old.Tag;
  FState.Edges[N].Off := Old.Off;
  FState.Edges[N].Pattern := Old.Pattern;
  FState.Edges[N].Paint := Old.Paint;
  FState.Edges[N].Selected := Old.Selected;
  if Has(FTouched, Edge) and not Has(FTouched, N) then
    Append(FTouched, N);
  for I := 0 to FaceCount - 1 do
  begin
    if FState.Faces[I].Dead then Continue;
    Loops := nil;
    Changed := False;
    for J := 0 to High(FState.Faces[I].Loops) do
    begin
      Loop := FState.Faces[I].Loops[J];
      for K := 0 to High(Loop) do
      begin
        P := Loop[K];
        Q := Loop[(K + 1) mod Length(Loop)];
        if ((P = Old.A) and (Q = Old.B)) or ((P = Old.B) and (Q = Old.A)) then
        begin
          if not Changed then
            Loops := System.Copy(FState.Faces[I].Loops);
          Changed := True;
          Loops[J] := System.Copy(Loop);
          Insert(Point, Loops[J], K + 1);
          Break;
        end;
      end;
    end;
    if Changed then
      FState.Faces[I].Loops := Loops;
  end;
end;

function TSketchModel.NewCurve(Like: Integer): Integer;
begin
  if Like = 0 then Exit(0);
  Inc(FState.LastCurve);
  Result := FState.LastCurve;
  if Like < 0 then Result := -Result;
end;

function TSketchModel.NewEdge(A, B: Integer; Curve: Integer; Soft: Boolean): Integer;
begin
  Result := EdgeCount;
  SetLength(FState.Edges, Result + 1);
  FState.Edges[Result] := Default(TSketchEdge);
  FState.Edges[Result].A := A;
  FState.Edges[Result].B := B;
  FState.Edges[Result].Curve := Curve;
  FState.Edges[Result].Soft := Soft;
  FState.Edges[Result].Smooth := Soft;
end;

{ Where P is on the line from A to B, from 0 to 1, and how far beside it }
function PlaceOnLine(const P, A, B: TVector3; out Aside: Double): Double;
var
  Way: TVector3;
  Size: Double;
begin
  Way := Sub3(B, A);
  Size := Dot3(Way, Way);
  Result := 0;
  if Size > 0 then
    Result := Dot3(Sub3(P, A), Way) / Size;
  Aside := Length3(Sub3(P, Add3(A, Scale3(Way, Result))));
end;

{ An existing point, a new one within an edge, or a new one }
function TSketchModel.NewPoint(const P: TVector3): Integer;
var
  I: Integer;
  Place, Aside: Double;
begin
  for I := 0 to PointCount - 1 do
    if (Abs(FState.Points[I].X - P.X) <= SamePoint) and
      (Abs(FState.Points[I].Y - P.Y) <= SamePoint) and
      (Abs(FState.Points[I].Z - P.Z) <= SamePoint) then Exit(I);
  Result := PointCount;
  SetLength(FState.Points, Result + 1);
  FState.Points[Result] := P;
  for I := 0 to EdgeCount - 1 do
  begin
    if FState.Edges[I].Dead then Continue;
    Place := PlaceOnLine(P, FState.Points[FState.Edges[I].A], FState.Points[FState.Edges[I].B],
      Aside);
    if (Place > 0) and (Place < 1) and (Aside <= SamePoint) then
    begin
      SplitEdge(I, Result);
      Exit;
    end;
  end;
end;

procedure TSketchModel.AddEdge(const P, Q: TVector3; Curve: Integer; Soft: Boolean);
var
  A, B, C, I, J, N, Edge: Integer;
  Places: array of Double;
  Stops: TIndexes;
  Place, Aside, Other, Size, Denominator, S, T: Double;
  D1, D2, R, M: TVector3;
  Swap: Integer;

  procedure Stop(At: Double; Point: Integer);
  begin
    if Has(Stops, Point) then Exit;
    Append(Stops, Point);
    SetLength(Places, Length(Stops));
    Places[High(Places)] := At;
  end;

begin
  if Length3(Sub3(P, Q)) <= SamePoint then Exit;
  A := NewPoint(P);
  B := NewPoint(Q);
  if A = B then Exit;
  Places := nil;
  Stops := nil;
  Stop(0, A);
  Stop(1, B);
  D1 := Sub3(FState.Points[B], FState.Points[A]);
  Size := Dot3(D1, D1);
  { Where it crosses other edges }
  N := EdgeCount;
  for I := 0 to N - 1 do
  begin
    if FState.Edges[I].Dead or (FState.Edges[I].A = A) or (FState.Edges[I].A = B) or
      (FState.Edges[I].B = A) or (FState.Edges[I].B = B) then Continue;
    D2 := Sub3(FState.Points[FState.Edges[I].B], FState.Points[FState.Edges[I].A]);
    R := Sub3(FState.Points[FState.Edges[I].A], FState.Points[A]);
    Other := Dot3(D1, D2);
    Denominator := Size * Dot3(D2, D2) - Other * Other;
    if Denominator <= 1e-12 * Size * Dot3(D2, D2) then Continue;
    S := (Dot3(R, D1) * Dot3(D2, D2) - Dot3(R, D2) * Other) / Denominator;
    T := (Dot3(R, D1) * Other - Dot3(R, D2) * Size) / Denominator;
    if (S <= 0) or (S >= 1) or (T <= 0) or (T >= 1) then Continue;
    M := Add3(FState.Points[A], Scale3(D1, S));
    if Length3(Sub3(M, Add3(FState.Points[FState.Edges[I].A], Scale3(D2, T)))) > SamePoint then
      Continue;
    NewPoint(M);
  end;
  { All points on the way, old and new }
  for I := 0 to PointCount - 1 do
  begin
    Place := PlaceOnLine(FState.Points[I], FState.Points[A], FState.Points[B], Aside);
    if (Place > 0) and (Place < 1) and (Aside <= SamePoint * 2) then
      Stop(Place, I);
  end;
  for I := 1 to High(Stops) do
    for J := I downto 1 do
      if Places[J] < Places[J - 1] then
      begin
        Swap := Stops[J];
        Stops[J] := Stops[J - 1];
        Stops[J - 1] := Swap;
        Place := Places[J];
        Places[J] := Places[J - 1];
        Places[J - 1] := Place;
      end;
  for I := 1 to High(Stops) do
  begin
    C := Stops[I - 1];
    Edge := EdgeBetween(C, Stops[I]);
    if Edge < 0 then
      Edge := NewEdge(C, Stops[I], Curve, Soft)
    else if not Soft then
      FState.Edges[Edge].Soft := False;
    if not Has(FTouched, Edge) then
      Append(FTouched, Edge);
  end;
end;

{ Faces }

procedure TSketchModel.AddFace(const Loops: TLoops; const Normal: TVector3; Selected: Boolean;
  const Paint: TFacePaint);
begin
  SetLength(FState.Faces, FaceCount + 1);
  FState.Faces[FaceCount - 1].Loops := Loops;
  FState.Faces[FaceCount - 1].Normal := Normal;
  FState.Faces[FaceCount - 1].Paint := Paint;
  FState.Faces[FaceCount - 1].Hidden := False;
  FState.Faces[FaceCount - 1].Selected := Selected;
  FState.Faces[FaceCount - 1].Dead := False;
end;

{ Finds the parts that the edges cut a plane into, and gives each one a face or none. A part
  has one when it was part of a face before, when Change adds it, or when one of the Drawn
  edges closes its outline. }
procedure TSketchModel.ResolvePlane(const Origin, Normal: TVector3; const Drawn: TIndexes;
  const Change: TPlaneChange);
const
  { Places in a triangle, as shares of its corners }
  Shares: array[0..2, 0..2] of Double = ((1 / 3, 1 / 3, 1 / 3), (0.51, 0.3, 0.19),
    (0.23, 0.31, 0.46));
type
  THalf = record
    Start, Finish: Integer;
    Edge: Integer;
    Angle: Double;
    Cycle: Integer;
    Gone: Boolean;
  end;
  TOutlines = array of TFlatPoints;
  TCycle = record
    Corners: TIndexes;
    Edges: TIndexes;
    Flat: TFlatPoints;
    Area: Double;
    Group: Integer;
    Holes: TIndexes;
  end;
var
  U, V: TVector3;
  Local, Groups: TIndexes;
  Flat: TFlatPoints;
  Half: array of THalf;
  { The half edges that begin at a point, by angle }
  Leaving: array of TIndexes;
  Cycles: array of TCycle;
  Old: TIndexes;
  ChangeFlat: TOutlines;
  I, J, K, N, Best, Cover: Integer;
  Loops: TLoops;
  Pieces: TOutlines;
  Corners: TIndexes;
  Middle: TFlatPoint;
  Spots: array[0..2] of TFlatPoint;
  Size, Largest: Double;
  P: TVector3;
  FaceNormal: TVector3;
  Paint: TFacePaint;
  Covered, Again, Closed, Picked: Boolean;
  Fresh: array of TSketchFace;

  function Project(const Q: TVector3): TFlatPoint;
  begin
    Result.X := Dot3(Sub3(Q, Origin), U);
    Result.Y := Dot3(Sub3(Q, Origin), V);
  end;

  function InPlane(Point: Integer): Boolean;
  begin
    Result := Abs(Dot3(Sub3(FState.Points[Point], Origin), Normal)) <= SamePlane;
  end;

  function LocalOf(Point: Integer): Integer;
  begin
    for Result := 0 to High(Local) do
      if Local[Result] = Point then Exit;
    Result := Length(Local);
    Append(Local, Point);
    SetLength(Flat, Length(Local));
    Flat[Result] := Project(FState.Points[Point]);
    Append(Groups, Result);
  end;

  function GroupOf(Point: Integer): Integer;
  begin
    while Groups[Point] <> Point do
      Point := Groups[Point];
    Result := Point;
  end;

  procedure AddHalf(A, B, Edge: Integer);
  begin
    SetLength(Half, Length(Half) + 1);
    with Half[High(Half)] do
    begin
      Start := A;
      Finish := B;
      Edge := Edge;
      Angle := ArcTan2(Flat[B].Y - Flat[A].Y, Flat[B].X - Flat[A].X);
      Cycle := -1;
      Gone := False;
    end;
    Half[High(Half)].Edge := Edge;
  end;

  { The way that keeps the inside at its left }
  function NextHalf(H: Integer): Integer;
  var
    Point, Place, M: Integer;
  begin
    Point := Half[H].Finish;
    M := Length(Leaving[Point]);
    Place := 0;
    while Leaving[Point][Place] <> H xor 1 do
      Inc(Place);
    repeat
      Place := (Place + M - 1) mod M;
      Result := Leaving[Point][Place];
    until not Half[Result].Gone;
  end;

  procedure Trace;
  var
    H, First, M: Integer;
  begin
    Cycles := nil;
    for H := 0 to High(Half) do
      Half[H].Cycle := -1;
    for First := 0 to High(Half) do
    begin
      if Half[First].Gone or (Half[First].Cycle >= 0) then Continue;
      M := Length(Cycles);
      SetLength(Cycles, M + 1);
      H := First;
      repeat
        Half[H].Cycle := M;
        Append(Cycles[M].Corners, Local[Half[H].Start]);
        Append(Cycles[M].Edges, Half[H].Edge);
        SetLength(Cycles[M].Flat, Length(Cycles[M].Flat) + 1);
        Cycles[M].Flat[High(Cycles[M].Flat)] := Flat[Half[H].Start];
        H := NextHalf(H);
      until H = First;
      Cycles[M].Area := FlatArea(Cycles[M].Flat);
      Cycles[M].Group := GroupOf(Half[First].Start);
    end;
  end;

  function InLoops(const Q: TFlatPoint; const Outlines: array of TFlatPoints): Boolean;
  var
    L: Integer;
  begin
    Result := False;
    for L := 0 to High(Outlines) do
      if IsInside(Q, Outlines[L]) then
        Result := not Result;
  end;

  function FaceOutlines(Face: Integer): TOutlines;
  var
    L, M: Integer;
  begin
    Result := nil;
    SetLength(Result, Length(FState.Faces[Face].Loops));
    for L := 0 to High(Result) do
    begin
      SetLength(Result[L], Length(FState.Faces[Face].Loops[L]));
      for M := 0 to High(Result[L]) do
        Result[L][M] := Project(FState.Points[FState.Faces[Face].Loops[L][M]]);
    end;
  end;

  function InFace(const Q: TFlatPoint; Face: Integer): Boolean;
  begin
    Result := InLoops(Q, FaceOutlines(Face));
  end;

  { Without the holes, which come after the outline }
  function AreaOf(const Outlines: array of TFlatPoints): Double;
  var
    L: Integer;
  begin
    Result := Abs(FlatArea(Outlines[0]));
    for L := 1 to High(Outlines) do
      Result := Result - Abs(FlatArea(Outlines[L]));
  end;

  function IsSame(Area, Other: Double): Boolean;
  begin
    Result := Abs(Area - Other) <= 1e-6 * Max(Area, Other);
  end;

  { Whether a face lies at the inner side of an edge of this part }
  function Borders(Face: Integer; const Outlines: TLoops): Boolean;
  var
    L, M, A, B: Integer;
    IsTurned: Boolean;

    function HasPair: Boolean;
    var
      N, O: Integer;
    begin
      for N := 0 to High(FState.Faces[Face].Loops) do
        for O := 0 to High(FState.Faces[Face].Loops[N]) do
          if (FState.Faces[Face].Loops[N][O] = A) and (FState.Faces[Face].Loops[N][
            (O + 1) mod Length(FState.Faces[Face].Loops[N])] = B) then Exit(True);
      Result := False;
    end;

  begin
    IsTurned := Dot3(FState.Faces[Face].Normal, Normal) < 0;
    for L := 0 to High(Outlines) do
      for M := 0 to High(Outlines[L]) do
      begin
        A := Outlines[L][M];
        B := Outlines[L][(M + 1) mod Length(Outlines[L])];
        if IsTurned then
        begin
          A := B;
          B := Outlines[L][M];
        end;
        if HasPair then Exit(True);
      end;
    Result := False;
  end;

begin
  PlaneAxes(Normal, U, V);
  Old := nil;
  for I := 0 to FaceCount - 1 do
    if not FState.Faces[I].Dead and
      (Length3(Cross3(FState.Faces[I].Normal, Normal)) < 1e-5) and
      InPlane(FState.Faces[I].Loops[0][0]) then
      Append(Old, I);
  if (Length(Old) = 0) and (Length(Drawn) = 0) and not Change.Used then Exit;

  Local := nil;
  Groups := nil;
  Flat := nil;
  Half := nil;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and InPlane(FState.Edges[I].A) and InPlane(FState.Edges[I].B) then
    begin
      J := LocalOf(FState.Edges[I].A);
      K := LocalOf(FState.Edges[I].B);
      AddHalf(J, K, I);
      AddHalf(K, J, I);
      Groups[GroupOf(J)] := GroupOf(K);
    end;
  Leaving := nil;
  SetLength(Leaving, Length(Local));
  for I := 0 to High(Half) do
  begin
    J := Half[I].Start;
    N := Length(Leaving[J]);
    while (N > 0) and (Half[Leaving[J][N - 1]].Angle > Half[I].Angle) do
      Dec(N);
    Insert(I, Leaving[J], N);
  end;

  { An edge with the same part on both sides is no border. }
  repeat
    Trace;
    Again := False;
    for I := 0 to Length(Half) div 2 - 1 do
      if not Half[I * 2].Gone and (Half[I * 2].Cycle = Half[I * 2 + 1].Cycle) then
      begin
        Half[I * 2].Gone := True;
        Half[I * 2 + 1].Gone := True;
        Again := True;
      end;
  until not Again;

  { The outer side of a group of edges is a hole in the part around it. Without some edges
    a group can fall apart, but then its parts lie beside or inside of each other as well. }
  for I := 0 to High(Cycles) do
  begin
    if Cycles[I].Area >= 0 then Continue;
    Best := -1;
    for J := 0 to High(Cycles) do
    begin
      if (Cycles[J].Area <= 0) or ((Best >= 0) and (Cycles[J].Area >= Cycles[Best].Area)) or
        (Cycles[J].Area <= -Cycles[I].Area * (1 + 1e-9)) then Continue;
      { A corner of both is neither inside nor outside, so all have a say. }
      N := 0;
      K := 0;
      for Cover := 0 to High(Cycles[I].Corners) do
        if not Has(Cycles[J].Corners, Cycles[I].Corners[Cover]) then
        begin
          Inc(K);
          if IsInside(Cycles[I].Flat[Cover], Cycles[J].Flat) then Inc(N);
        end;
      if (K > 0) and (N * 2 > K) then Best := J;
    end;
    if Best >= 0 then
      Append(Cycles[Best].Holes, I);
  end;

  ChangeFlat := nil;
  if Change.Used then
  begin
    SetLength(ChangeFlat, Length(Change.Loops));
    for I := 0 to High(ChangeFlat) do
    begin
      SetLength(ChangeFlat[I], Length(Change.Loops[I]));
      for J := 0 to High(ChangeFlat[I]) do
        ChangeFlat[I][J] := Project(Change.Loops[I][J]);
    end;
  end;

  Fresh := nil;
  for I := 0 to High(Cycles) do
  begin
    if Cycles[I].Area <= SamePoint * SamePoint then Continue;
    Loops := nil;
    Pieces := nil;
    SetLength(Loops, Length(Cycles[I].Holes) + 1);
    SetLength(Pieces, Length(Loops));
    Loops[0] := Cycles[I].Corners;
    Pieces[0] := Cycles[I].Flat;
    for J := 0 to High(Cycles[I].Holes) do
    begin
      Loops[J + 1] := Cycles[Cycles[I].Holes[J]].Corners;
      Pieces[J + 1] := Cycles[Cycles[I].Holes[J]].Flat;
    end;
    { The middle of the largest triangle is surely inside. }
    Corners := CutTriangles(Pieces, Loops);
    Largest := 0;
    Middle := Cycles[I].Flat[0];
    for J := 0 to Length(Corners) div 3 - 1 do
    begin
      P := Cross3(Sub3(FState.Points[Corners[J * 3 + 1]], FState.Points[Corners[J * 3]]),
        Sub3(FState.Points[Corners[J * 3 + 2]], FState.Points[Corners[J * 3]]));
      Size := Length3(P);
      if Size <= Largest then Continue;
      Largest := Size;
      for K := 0 to High(Spots) do
        Spots[K] := Project(Add3(Scale3(FState.Points[Corners[J * 3]], Shares[K, 0]),
          Add3(Scale3(FState.Points[Corners[J * 3 + 1]], Shares[K, 1]),
          Scale3(FState.Points[Corners[J * 3 + 2]], Shares[K, 2]))));
    end;
    if Largest > 0 then Middle := Spots[0];
    { Where two faces are joined, the middle can lie just between them, in none of the two. }
    Cover := -1;
    for K := 0 to High(Spots) do
      for J := 0 to High(Old) do
        if (Cover < 0) and (Largest > 0) and InFace(Spots[K], Old[J]) then
          Cover := Old[J];
    { A hole whose outline is no longer closed belongs to the face around it. }
    for J := 0 to High(Old) do
      if (Cover < 0) and Borders(Old[J], Loops) then Cover := Old[J];
    Covered := Cover >= 0;
    Picked := False;
    Paint := NoPaint;
    FaceNormal := FrontOf(Normal);
    if Covered then
    begin
      FaceNormal := FState.Faces[Cover].Normal;
      Picked := FState.Faces[Cover].Selected;
      Paint := FState.Faces[Cover].Paint;
    end;
    if Change.Used and InLoops(Middle, ChangeFlat) then
      if not Covered or (Change.Rule in [crTurn, crFill]) or
        ((Change.Rule = crMeet) and (Dot3(FaceNormal, Change.Normal) < 0)) then
      begin
        Covered := not Covered or (Change.Rule = crFill);
        FaceNormal := Change.Normal;
        Paint := Change.Paint;
      end
      else if (Change.Rule = crJoin) and IsSame(AreaOf(Pieces), AreaOf(ChangeFlat)) then
      begin
        if IsPainted(Change.Paint) then Paint := Change.Paint;
        if IsSame(AreaOf(Pieces), AreaOf(FaceOutlines(Cover))) then
        begin
          FaceNormal := Change.Normal;
          Paint := Change.Paint;
        end;
      end;
    if not Covered then
    begin
      Closed := False;
      for J := 0 to High(Cycles[I].Edges) do
        if Has(Drawn, Cycles[I].Edges[J]) then Closed := True;
      if not Closed then Continue;
    end;
    if Dot3(FaceNormal, Normal) < 0 then
      Loops := Reversed(Loops);
    SetLength(Fresh, Length(Fresh) + 1);
    Fresh[High(Fresh)].Loops := Loops;
    Fresh[High(Fresh)].Normal := FaceNormal;
    Fresh[High(Fresh)].Selected := Picked;
    Fresh[High(Fresh)].Paint := Paint;
    Fresh[High(Fresh)].Hidden := (Cover >= 0) and FState.Faces[Cover].Hidden;
    if Cover >= 0 then
      Fresh[High(Fresh)].HiddenIn := FState.Faces[Cover].HiddenIn;
  end;
  for I := 0 to High(Old) do
    FState.Faces[Old[I]].Dead := True;
  for I := 0 to High(Fresh) do
  begin
    AddFace(Fresh[I].Loops, Fresh[I].Normal, Fresh[I].Selected, Fresh[I].Paint);
    FState.Faces[FaceCount - 1].Hidden := Fresh[I].Hidden;
    FState.Faces[FaceCount - 1].HiddenIn := Fresh[I].HiddenIn;
  end;
end;

const
  NoChange: TPlaneChange = (Used: False; Rule: crTurn; Loops: nil; Normal: (X: 0; Y: 0; Z: 0);
    Paint: (Front: 0; Back: 0; FrontMap: nil; BackMap: nil; Tag: 0; Off: False));

procedure TSketchModel.SplitFaces;
var
  Drawn: TIndexes;
  Origins, Normals: TVectors;
  I, M, N: Integer;
  P: TVector3;
  IsKnown: Boolean;
begin
  Drawn := nil;
  Origins := nil;
  Normals := nil;
  for I in FTouched do
  begin
    if FState.Edges[I].Dead then Continue;
    Append(Drawn, I);
    for N := 0 to FaceCount - 1 do
    begin
      if FState.Faces[N].Dead then Continue;
      P := FState.Points[FState.Faces[N].Loops[0][0]];
      if (Abs(Dot3(Sub3(FState.Points[FState.Edges[I].A], P), FState.Faces[N].Normal)) >
        SamePlane) or (Abs(Dot3(Sub3(FState.Points[FState.Edges[I].B], P),
        FState.Faces[N].Normal)) > SamePlane) then Continue;
      IsKnown := False;
      for M := 0 to High(Normals) do
        IsKnown := IsKnown or (Length3(Cross3(Normals[M], FState.Faces[N].Normal)) < 1e-6) and
          (Abs(Dot3(Sub3(P, Origins[M]), Normals[M])) <= SamePlane);
      if IsKnown then Continue;
      Origins := Origins + [P];
      Normals := Normals + [FState.Faces[N].Normal];
    end;
  end;
  for I := 0 to High(Normals) do
    ResolvePlane(Origins[I], Normals[I], Drawn, NoChange);
end;

procedure TSketchModel.CloseFaces;
var
  Drawn: TIndexes;
  Origins, Normals: TVectors;
  I, J, K, N: Integer;
  Way, Other, Normal: TVector3;

  procedure AddPlane(const Origin, APlane: TVector3);
  var
    M: Integer;
  begin
    for M := 0 to High(Normals) do
      if (Length3(Cross3(Normals[M], APlane)) < 1e-6) and
        (Abs(Dot3(Sub3(Origin, Origins[M]), Normals[M])) <= SamePlane) then Exit;
    SetLength(Origins, Length(Origins) + 1);
    SetLength(Normals, Length(Origins));
    Origins[High(Origins)] := Origin;
    Normals[High(Normals)] := APlane;
  end;

begin
  { An edge that has faces on both sides already closes nothing new when it is drawn again.
    Otherwise the foot of a tower would get a face within the body. }
  Drawn := nil;
  for I := 0 to High(FTouched) do
    if not FState.Edges[FTouched[I]].Dead and (Length(FacesAt(FTouched[I])) < 2) then
      Append(Drawn, FTouched[I]);
  Origins := nil;
  Normals := nil;
  for I := 0 to High(Drawn) do
  begin
    J := FState.Edges[Drawn[I]].A;
    K := FState.Edges[Drawn[I]].B;
    Way := Normalize3(Sub3(FState.Points[K], FState.Points[J]));
    for N := 0 to EdgeCount - 1 do
    begin
      if FState.Edges[N].Dead or (N = Drawn[I]) then Continue;
      if (FState.Edges[N].A <> J) and (FState.Edges[N].B <> J) and
        (FState.Edges[N].A <> K) and (FState.Edges[N].B <> K) then Continue;
      Other := Normalize3(Sub3(FState.Points[FState.Edges[N].B],
        FState.Points[FState.Edges[N].A]));
      Normal := Cross3(Way, Other);
      if Length3(Normal) < 1e-5 then Continue;
      AddPlane(FState.Points[J], Normalize3(Normal));
    end;
    { It can also lie on a face without a connection to its outline. }
    for N := 0 to FaceCount - 1 do
      if not FState.Faces[N].Dead and
        (Abs(Dot3(Sub3(FState.Points[J], FState.Points[FState.Faces[N].Loops[0][0]]),
        FState.Faces[N].Normal)) <= SamePlane) and
        (Abs(Dot3(Sub3(FState.Points[K], FState.Points[FState.Faces[N].Loops[0][0]]),
        FState.Faces[N].Normal)) <= SamePlane) then
        AddPlane(FState.Points[J], FState.Faces[N].Normal);
  end;
  for I := 0 to High(Normals) do
    ResolvePlane(Origins[I], Normals[I], Drawn, NoChange);
end;

procedure TSketchModel.DrawPath(const Path: array of TVector3; Closed, Round: Boolean);
begin
  AddPath(Path, Closed, NewCurve(Ord(Round)));
end;

procedure TSketchModel.DrawPolygon(const Corners: array of TVector3);
begin
  AddPath(Corners, True, NewCurve(-1));
end;

procedure TSketchModel.AddPath(const Path: array of TVector3; Closed: Boolean; Curve: Integer);
var
  I: Integer;
begin
  for I := 1 to High(Path) do
    AddEdge(Path[I - 1], Path[I], Curve);
  if Closed and (Length(Path) > 2) then
    AddEdge(Path[High(Path)], Path[0], Curve);
  CloseFaces;
end;

{ Joins the two faces beside an edge, if they are parts of the same plane }
{ Two faces in one plane that become one. The paint of the larger one stays, but any paint
  is more than none. }
procedure TSketchModel.JoinPaint(A, B: Integer);
var
  C: Integer;
  IsLess: Boolean;
begin
  IsLess := FaceArea(A) < FaceArea(B);
  if IsPainted(FState.Faces[A].Paint) <> IsPainted(FState.Faces[B].Paint) then
    IsLess := IsPainted(FState.Faces[B].Paint);
  if IsLess then
  begin
    C := A;
    A := B;
    B := C;
  end;
  FState.Faces[B].Paint := FState.Faces[A].Paint;
  if Dot3(FState.Faces[A].Normal, FState.Faces[B].Normal) > 0 then Exit;
  FState.Faces[B].Normal := Scale3(FState.Faces[B].Normal, -1);
  FState.Faces[B].Loops := Reversed(FState.Faces[B].Loops);
end;

{ Joins what grew with what is beside it, unless that would lose a paint }
procedure TSketchModel.MergeAlike(Edge: Integer);
var
  Beside: TIndexes;
begin
  Beside := FacesAt(Edge);
  if (Length(Beside) = 2) and
    (FState.Faces[Beside[0]].Paint.Front = FState.Faces[Beside[1]].Paint.Front) and
    (FState.Faces[Beside[0]].Paint.Back = FState.Faces[Beside[1]].Paint.Back) then
    MergeFaces(Edge);
end;

procedure TSketchModel.MergeFaces(Edge: Integer);
var
  Beside: TIndexes;
  Origin, Normal: TVector3;
begin
  Beside := FacesAt(Edge);
  if Length(Beside) <> 2 then Exit;
  Normal := FState.Faces[Beside[0]].Normal;
  if Length3(Cross3(Normal, FState.Faces[Beside[1]].Normal)) > 1e-5 then Exit;
  JoinPaint(Beside[0], Beside[1]);
  Origin := FState.Points[FState.Edges[Edge].A];
  FState.Edges[Edge].Dead := True;
  ResolvePlane(Origin, Normal, nil, NoChange);
end;

{ Joins two edges that go straight on at a point where nothing else is }
procedure TSketchModel.HealPoints(const Points: TIndexes);
var
  I, J, K, M, First, Second, Count, A, B: Integer;
  Loops: TLoops;
  Changed: Boolean;
begin
  for I := 0 to High(Points) do
  begin
    Count := 0;
    First := -1;
    Second := -1;
    for J := 0 to EdgeCount - 1 do
      if not FState.Edges[J].Dead and
        ((FState.Edges[J].A = Points[I]) or (FState.Edges[J].B = Points[I])) then
      begin
        Inc(Count);
        if First < 0 then First := J else Second := J;
      end;
    if Count <> 2 then Continue;
    if (FState.Edges[First].Curve <> 0) or (FState.Edges[Second].Curve <> 0) or
      (FState.Edges[First].Soft <> FState.Edges[Second].Soft) or
      (FState.Edges[First].Paint <> FState.Edges[Second].Paint) then Continue;
    A := FState.Edges[First].A + FState.Edges[First].B - Points[I];
    B := FState.Edges[Second].A + FState.Edges[Second].B - Points[I];
    if (A = B) or (EdgeBetween(A, B) >= 0) then Continue;
    if Dot3(Normalize3(Sub3(FState.Points[Points[I]], FState.Points[A])),
      Normalize3(Sub3(FState.Points[B], FState.Points[Points[I]]))) < 1 - SameDirection then
      Continue;
    FState.Edges[First].A := A;
    FState.Edges[First].B := B;
    FState.Edges[Second].Dead := True;
    for J := 0 to FaceCount - 1 do
    begin
      if FState.Faces[J].Dead then Continue;
      Changed := False;
      Loops := nil;
      for K := 0 to High(FState.Faces[J].Loops) do
        for M := 0 to High(FState.Faces[J].Loops[K]) do
          if FState.Faces[J].Loops[K][M] = Points[I] then
          begin
            if not Changed then
              Loops := System.Copy(FState.Faces[J].Loops);
            Changed := True;
            Loops[K] := System.Copy(FState.Faces[J].Loops[K]);
            Delete(Loops[K], M, 1);
            Break;
          end;
      if Changed then
        FState.Faces[J].Loops := Loops;
    end;
  end;
end;

function TSketchModel.GoesIn(Face: Integer): Boolean;
var
  Beside, Loop: TIndexes;
  I, J, K, Next: Integer;
  Inward, Normal: TVector3;
begin
  Normal := FState.Faces[Face].Normal;
  for I := 0 to High(FState.Faces[Face].Loops) do
  begin
    Loop := FState.Faces[Face].Loops[I];
    for J := 0 to High(Loop) do
    begin
      Next := Loop[(J + 1) mod Length(Loop)];
      { The inside is at the left. }
      Inward := Cross3(Normal, Normalize3(Sub3(FState.Points[Next], FState.Points[Loop[J]])));
      Beside := FacesAt(EdgeBetween(Loop[J], Next));
      for K := 0 to High(Beside) do
        if (Beside[K] <> Face) and (Dot3(FState.Faces[Beside[K]].Normal, Normal) < -1e-5) and
          (Dot3(FState.Faces[Beside[K]].Normal, Inward) < -1e-5) then Exit(False);
    end;
  end;
  Result := True;
end;

function TSketchModel.Depth(Face: Integer): Double;
var
  T: TIndexes;
  Ray: TRay3;
  I: Integer;
  Way: Double;
  Middle: TVector3;
begin
  Result := 0;
  T := Triangulate(Face);
  for I := 0 to Length(T) div 3 - 1 do
  begin
    Middle := Scale3(Add3(FState.Points[T[I * 3]], Add3(FState.Points[T[I * 3 + 1]],
      FState.Points[T[I * 3 + 2]])), 1 / 3);
    Ray.Direction := Scale3(FState.Faces[Face].Normal, -1);
    Ray.Ahead := Ray.Direction;
    Ray.Origin := Add3(Middle, Scale3(Ray.Direction, SamePlane * 2));
    if FaceAt(Ray, Way) < 0 then Continue;
    Way := Way + SamePlane * 2;
    if (Result = 0) or (Way < Result) then
      Result := Way;
  end;
end;

{ The sides, the moved face and the face itself close a space. It is added to a body or cut
  out of it by turning around what is a face and what is not on all of its sides. A face that
  hangs on others by some edge takes them along and leaves nothing behind. One that is alone,
  or only touches a body where that is closed already, becomes the other end of a new body.
  So does one that has upright walls at less than half of its sides. With more of them it
  slides along the walls, and nothing grows at its open sides. }
procedure TSketchModel.PushPull(Face: Integer; Distance: Double);
var
  Loops: TLoops;
  Ends: array of TVectors;
  Starts: array of TVectors;
  Curves: array of TIndexes;
  Normal, Way, Side: TVector3;
  IsBody: Boolean;
  Outside: Double;
  Change: TPlaneChange;
  I, J, K, N, Edge, Curve: Integer;
  Old, New: TIndexes;
  Points: TIndexes;
  Beside: TIndexes;
  Paint: TFacePaint;
  { Sides with an upright wall, and whether there are other faces }
  Walls: Integer;
  HasOthers, Slides: Boolean;
  { Where just one other face is at the edge, that goes on or ends with the moved one. }
  Hangs: array of array of Boolean;
  IsClosed: Boolean;
  { The edges that go on along the way, and the paint of the faces that do }
  Rails: array of TSketchEdges;
  Sides: array of array of TFacePaint;

  { Whether the end of a dimension was at a corner that is not there any more }
  function IsLeft(const P, Corner: TVector3): Boolean;
  var
    L: Integer;
  begin
    Result := Length3(Sub3(P, Corner)) <= SamePoint;
    if not Result then Exit;
    for L := 0 to EdgeCount - 1 do
      if not FState.Edges[L].Dead and
        ((Length3(Sub3(FState.Points[FState.Edges[L].A], P)) <= SamePoint) or
        (Length3(Sub3(FState.Points[FState.Edges[L].B], P)) <= SamePoint)) then Exit(False);
  end;

  { What is behind the corners and sides of the face goes on as it is. }
  procedure FindSides(Loop, Corner, Edge: Integer);
  var
    L, M: Integer;
    Along, Across: TVector3;
  begin
    Rails[Loop][Corner] := Default(TSketchEdge);
    Sides[Loop][Corner] := WallPaint(Paint);
    if not IsBody then Exit;
    for L := 0 to EdgeCount - 1 do
      with FState.Edges[L] do
      begin
        if Dead or ((A <> Loops[Loop][Corner]) and (B <> Loops[Loop][Corner])) then Continue;
        Along := Normalize3(Sub3(FState.Points[A], FState.Points[B]));
        if Length3(Cross3(Along, Normal)) < 1e-5 then
          Rails[Loop][Corner] := FState.Edges[L];
      end;
    Beside := FacesAt(Edge);
    M := (Corner + 1) mod Length(Loops[Loop]);
    Across := Normalize3(Cross3(Sub3(Starts[Loop][M], Starts[Loop][Corner]), Normal));
    for L := 0 to High(Beside) do
      if (Beside[L] <> Face) and
        (Length3(Cross3(FState.Faces[Beside[L]].Normal, Across)) < 1e-5) then
        Sides[Loop][Corner] := FState.Faces[Beside[L]].Paint;
  end;

  { The outline of the moved face stays, also when it comes to lie in one plane with others. }
  function IsEnd(Edge: Integer): Boolean;
  begin
    Result := (Length3(Cross3(FState.Faces[Beside[0]].Normal, Normal)) < 1e-5) and
      (Abs(Dot3(Sub3(FState.Points[FState.Edges[Edge].A], Ends[0][0]), Normal)) <= SamePlane);
  end;

  { Whether no wall grows there }
  function IsOpen(Loop, Corner: Integer): Boolean;
  begin
    Result := Slides and not Hangs[Loop][Corner];
  end;

  function CurveBefore(Loop, Corner: Integer): Integer;
  begin
    Result := Curves[Loop][(Corner + Length(Curves[Loop]) - 1) mod Length(Curves[Loop])];
  end;

begin
  if Abs(Distance) <= SamePoint then Exit;
  Loops := FState.Faces[Face].Loops;
  Normal := FState.Faces[Face].Normal;
  Way := Scale3(Normal, Distance);
  Paint := FState.Faces[Face].Paint;
  Starts := nil;
  Ends := nil;
  Curves := nil;
  Old := nil;
  Points := nil;
  SetLength(Starts, Length(Loops));
  SetLength(Ends, Length(Loops));
  SetLength(Curves, Length(Loops));
  SetLength(Hangs, Length(Loops));
  IsClosed := True;
  IsBody := False;
  Walls := 0;
  HasOthers := False;
  for I := 0 to High(Loops) do
  begin
    N := Length(Loops[I]);
    SetLength(Starts[I], N);
    SetLength(Ends[I], N);
    SetLength(Curves[I], N);
    SetLength(Hangs[I], N);
    for J := 0 to N - 1 do
    begin
      Starts[I][J] := FState.Points[Loops[I][J]];
      Ends[I][J] := Add3(Starts[I][J], Way);
      Append(Points, Loops[I][J]);
      Edge := EdgeBetween(Loops[I][J], Loops[I][(J + 1) mod N]);
      if Edge < 0 then
        raise ESketchError.Create('A face has no edge at one of its sides.');
      Append(Old, Edge);
      Curves[I][J] := FState.Edges[Edge].Curve;
      K := Length(FacesAt(Edge));
      Hangs[I][J] := K = 2;
      { What hangs in a hole does not close anything. }
      if (K = 2) and (I = 0) then IsBody := True;
      Beside := FacesAt(Edge);
      for K := 0 to High(Beside) do
        if (Beside[K] <> Face) and
          (Abs(Dot3(FState.Faces[Beside[K]].Normal, Normal)) > 1e-5) then HasOthers := True;
      if Length(Beside) > 1 then Inc(Walls);
      K := Length(FacesAt(Edge));
      if K < 2 then IsClosed := False;
    end;
  end;
  IsBody := IsBody or IsClosed;
  Slides := False;
  if IsBody and not HasOthers and (Walls < Length(Points)) then
  begin
    Slides := Walls * 2 >= Length(Points);
    IsBody := Slides;
  end;
  SetLength(Rails, Length(Loops));
  SetLength(Sides, Length(Loops));
  for I := 0 to High(Loops) do
  begin
    N := Length(Loops[I]);
    SetLength(Rails[I], N);
    SetLength(Sides[I], N);
    for J := 0 to N - 1 do
      FindSides(I, J, EdgeBetween(Loops[I][J], Loops[I][(J + 1) mod N]));
  end;
  { Outward from the new space, unless that is cut out of a body }
  Outside := 1;
  if IsBody then
  begin
    FState.Faces[Face].Dead := True;
    if Distance < 0 then Outside := -1;
  end
  else if Distance > 0 then
  begin
    { It becomes the back side. }
    FState.Faces[Face].Normal := Scale3(Normal, -1);
    FState.Faces[Face].Loops := Reversed(Loops);
  end;

  FTouched := nil;
  for I := 0 to High(Loops) do
  begin
    N := Length(Loops[I]);
    Curve := 0;
    for J := 0 to N - 1 do
    begin
      { The new circle gets a number of its own. }
      if (J = 0) or (Curves[I][J] <> Curves[I][J - 1]) then
        Curve := NewCurve(Curves[I][J]);
      AddEdge(Ends[I][J], Ends[I][(J + 1) mod N], Curve);
      if IsOpen(I, J) and IsOpen(I, (J + N - 1) mod N) then Continue;
      K := Length(FTouched);
      AddEdge(Starts[I][J], Ends[I][J], 0, Rails[I][J].Soft or
        ((Curves[I][J] > 0) and (Curves[I][J] = CurveBefore(I, J))));
      if (Rails[I][J].Smooth or Rails[I][J].Hidden or (Rails[I][J].HiddenIn <> nil)) and
        (Distance > 0) then
        for K := K to High(FTouched) do
        begin
          FState.Edges[FTouched[K]].Smooth := Rails[I][J].Smooth;
          FState.Edges[FTouched[K]].Hidden := Rails[I][J].Hidden;
          FState.Edges[FTouched[K]].HiddenIn := Rails[I][J].HiddenIn;
        end;
    end;
  end;
  New := System.Copy(FTouched);

  Change.Used := True;
  for I := 0 to High(Loops) do
  begin
    N := Length(Loops[I]);
    for J := 0 to N - 1 do
    begin
      if IsOpen(I, J) then Continue;
      K := (J + 1) mod N;
      { A wall that is there already belongs to both bodies then. }
      Change.Rule := crKeep;
      if Hangs[I][J] then Change.Rule := crTurn;
      SetLength(Change.Loops, 1);
      SetLength(Change.Loops[0], 4);
      Change.Loops[0][0] := Starts[I][J];
      Change.Loops[0][1] := Starts[I][K];
      Change.Loops[0][2] := Ends[I][K];
      Change.Loops[0][3] := Ends[I][J];
      Side := Normalize3(Cross3(Sub3(Starts[I][K], Starts[I][J]), Normal));
      Change.Normal := Scale3(Side, Outside);
      Change.Paint := Sides[I][J];
      ResolvePlane(Starts[I][J], Side, nil, Change);
    end;
  end;
  Change.Rule := crTurn;
  Change.Loops := Ends;
  Change.Normal := Normal;
  if not IsBody and (Distance < 0) then
    Change.Normal := Scale3(Normal, -1);
  Change.Paint := Paint;
  ResolvePlane(Ends[0][0], Normal, nil, Change);

  { Edges that no longer separate anything }
  for I := 0 to High(FTouched) do
    if not Has(New, FTouched[I]) then Append(New, FTouched[I]);
  for I := 0 to High(Old) do
    if not Has(New, Old[I]) then Append(New, Old[I]);
  for I := 0 to High(New) do
  begin
    if FState.Edges[New[I]].Dead then Continue;
    Beside := FacesAt(New[I]);
    if Length(Beside) = 0 then
      FState.Edges[New[I]].Dead := True
    else if (Length(Beside) = 2) and not IsEnd(New[I]) then
      MergeAlike(New[I]);
  end;
  for I := 0 to High(New) do
  begin
    if not Has(Points, FState.Edges[New[I]].A) then Append(Points, FState.Edges[New[I]].A);
    if not Has(Points, FState.Edges[New[I]].B) then Append(Points, FState.Edges[New[I]].B);
  end;
  HealPoints(Points);

  { Dimensions go with the corners of the face, unless something still has a corner there. }
  for I := 0 to High(Starts) do
    for J := 0 to High(Starts[I]) do
      for K := 0 to SizeCount - 1 do
        if FState.Sizes[K].Kind = zkLength then
        begin
          if IsLeft(FState.Sizes[K].A, Starts[I][J]) then FState.Sizes[K].A := Ends[I][J];
          if IsLeft(FState.Sizes[K].B, Starts[I][J]) then FState.Sizes[K].B := Ends[I][J];
          StraightenSize(FState.Sizes[K]);
        end
        else if not FState.Sizes[K].Fixed and IsLeft(FState.Sizes[K].B, Starts[I][J]) then
        begin
          Way := Sub3(Ends[I][J], Starts[I][J]);
          FState.Sizes[K].A := Add3(FState.Sizes[K].A, Way);
          FState.Sizes[K].B := Add3(FState.Sizes[K].B, Way);
        end;
end;

{ The face goes from one station to the next. A station is the plane in the middle of a bend,
  so that the sides meet there, and the corners get to it along the path. Nothing else about
  the face changes, and so all sides are flat. }
function TSketchModel.FollowMe(Face: Integer; const Path: TSketchPath): Boolean;
type
  TStation = array of TVectors;
var
  P: TVectors;
  Rows: TIndexes;
  Ways: TVectors;
  Stations: array of TStation;
  Loops: TLoops;
  Curves: array of TIndexes;
  Normal, Middle, Side, Cap: TVector3;
  I, J, K, L, N, Edge, Curve, First: Integer;
  Best, Size, Largest, Turned, Outside: Double;
  IsBody, IsMoved, Soft: Boolean;
  Change: TPlaneChange;
  Old: TIndexLists;
  Loose, Free: array of record A, B: TVector3; end;
  Points, New: TIndexes;
  Corner: TIndexes;
  Paint: TFacePaint;

  { The numbers of the last station and of the next one, also around a closed path }
  function After(Station: Integer): Integer;
  begin
    Result := Station + 1;
    if Path.Closed and (Result = Length(Ways)) then Result := 0;
  end;

  { Where a corner that goes along Way meets a plane }
  function Along(const Q, Way, Origin, Plane: TVector3): TVector3;
  begin
    Result := Add3(Q, Scale3(Way, Dot3(Sub3(Origin, Q), Plane) / Dot3(Way, Plane)));
  end;

  function Moved(const Station: TStation; const Way, Origin, Plane: TVector3): TStation;
  var
    A, B: Integer;
  begin
    Result := nil;
    SetLength(Result, Length(Station));
    for A := 0 to High(Station) do
    begin
      SetLength(Result[A], Length(Station[A]));
      for B := 0 to High(Station[A]) do
        Result[A][B] := Along(Station[A][B], Way, Origin, Plane);
    end;
  end;

  { The direction of the plane at a bend, or zero when the path turns back }
  function Bend(const Before, Next: TVector3): TVector3;
  begin
    Result := Add3(Before, Next);
    if Length3(Result) < 1e-3 then
      Result := Vector3(0, 0, 0)
    else
      Result := Normalize3(Result);
  end;

  function DistanceTo(const Q, A, B: TVector3): Double;
  var
    Way: TVector3;
  begin
    Way := Sub3(B, A);
    Result := Length3(Sub3(Q, Add3(A, Scale3(Way,
      EnsureRange(Dot3(Sub3(Q, A), Way) / Dot3(Way, Way), 0, 1)))));
  end;

  { The path without places where it goes straight on, from the end where the face is }
  function ReadPath: Boolean;
  var
    Q: TVectors;
    Numbers: TIndexes;
    A, B, Count: Integer;
    Back: Boolean;

    function NearEnd(const E: TVector3): Double;
    begin
      Result := Length3(Sub3(E, Middle));
      if Abs(Dot3(Sub3(E, Middle), Normal)) > SamePlane then
        Result := Result + 1e9;
    end;

  begin
    Result := False;
    Q := nil;
    Numbers := nil;
    Count := Length(Path.Points);
    Back := not Path.Closed and (Count > 1) and
      (NearEnd(Path.Points[Count - 1]) < NearEnd(Path.Points[0]));
    for A := 0 to Count - 1 do
    begin
      B := A;
      if Back then B := Count - 1 - A;
      if (Length(Q) > 0) and (Length3(Sub3(Path.Points[B], Q[High(Q)])) <= SamePoint) then
        Continue;
      SetLength(Q, Length(Q) + 1);
      Q[High(Q)] := Path.Points[B];
      { The number belongs to what comes after the point. }
      if Back then Dec(B);
      if (B >= 0) and (B <= High(Path.Curves)) then
        Append(Numbers, Path.Curves[B])
      else
        Append(Numbers, 0);
    end;
    if Path.Closed and (Length(Q) > 1) and
      (Length3(Sub3(Q[High(Q)], Q[0])) <= SamePoint) then
    begin
      SetLength(Q, High(Q));
      SetLength(Numbers, Length(Q));
    end;
    Count := Length(Q);
    if (Count < 2) or (Path.Closed and (Count < 3)) then Exit;
    P := nil;
    Rows := nil;
    for A := 0 to Count - 1 do
    begin
      if Path.Closed or ((A > 0) and (A < Count - 1)) then
        if Dot3(Normalize3(Sub3(Q[A], Q[(A + Count - 1) mod Count])),
          Normalize3(Sub3(Q[(A + 1) mod Count], Q[A]))) > 1 - 1e-12 then Continue;
      SetLength(P, Length(P) + 1);
      P[High(P)] := Q[A];
      Append(Rows, Numbers[A]);
    end;
    Result := Length(P) > 1;
  end;

  { Nothing is to be seen of an edge that does not move. }
  function Stays(Station, Loop, At: Integer): Boolean;
  var
    B: Integer;
  begin
    B := (At + 1) mod Length(Loops[Loop]);
    Result := (Length3(Sub3(Stations[Station][Loop][At],
      Stations[After(Station)][Loop][At])) <= SamePoint) and
      (Length3(Sub3(Stations[Station][Loop][B], Stations[After(Station)][Loop][B])) <=
      SamePoint);
  end;

  { A face that does not belong to a body stays when a side covers it. }
  procedure ChooseRule(const Origin, Plane: TVector3);
  var
    A: Integer;
  begin
    Change.Rule := crMeet;
    for A := 0 to High(Free) do
      if (Length3(Cross3(Free[A].B, Plane)) < 1e-5) and
        (Abs(Dot3(Sub3(Origin, Free[A].A), Plane)) <= SamePlane) then
        Change.Rule := crFill;
  end;

  function WasLoose(const Q, R: TVector3): Boolean;
  var
    A: Integer;
  begin
    Result := False;
    for A := 0 to High(Loose) do
      if (DistanceTo(Q, Loose[A].A, Loose[A].B) <= SamePoint * 2) and
        (DistanceTo(R, Loose[A].A, Loose[A].B) <= SamePoint * 2) then Exit(True);
  end;

begin
  Result := False;
  Loops := FState.Faces[Face].Loops;
  Normal := FState.Faces[Face].Normal;
  Paint := FState.Faces[Face].Paint;
  Middle := Vector3(0, 0, 0);
  for I := 0 to High(Loops[0]) do
    Middle := Add3(Middle, Scale3(FState.Points[Loops[0][I]], 1 / Length(Loops[0])));
  if not ReadPath then Exit;

  { A closed path begins where the face is: at the nearest part that goes through it. }
  N := Length(P);
  if Path.Closed then
  begin
    Largest := 0;
    for I := 0 to N - 1 do
      Largest := Max(Largest, Abs(Dot3(Normalize3(Sub3(P[(I + 1) mod N], P[I])), Normal)));
    First := 0;
    Best := MaxDouble;
    for I := 0 to N - 1 do
    begin
      if Abs(Dot3(Normalize3(Sub3(P[(I + 1) mod N], P[I])), Normal)) < Largest - 0.01 then
        Continue;
      Size := DistanceTo(Middle, P[I], P[(I + 1) mod N]);
      if Size >= Best - SamePoint then Continue;
      Best := Size;
      First := I;
    end;
    P := Concat(System.Copy(P, First, N), System.Copy(P, 0, First));
    Rows := Concat(System.Copy(Rows, First, N), System.Copy(Rows, 0, First));
  end;
  Ways := nil;
  SetLength(Ways, N - Ord(not Path.Closed));
  for I := 0 to High(Ways) do
    Ways[I] := Normalize3(Sub3(P[(I + 1) mod N], P[I]));
  Turned := Dot3(Ways[0], Normal);
  if Abs(Turned) < 0.01 then Exit;
  if Turned > 0 then Turned := 1 else Turned := -1;

  Old := AllFacesAt;
  IsBody := True;
  Corner := nil;
  SetLength(Curves, Length(Loops));
  SetLength(Stations, N);
  SetLength(Stations[0], Length(Loops));
  for I := 0 to High(Loops) do
  begin
    SetLength(Curves[I], Length(Loops[I]));
    Stations[0][I] := FaceVectors(Face, I);
    for J := 0 to High(Loops[I]) do
    begin
      Edge := EdgeBetween(Loops[I][J], Loops[I][(J + 1) mod Length(Loops[I])]);
      if Edge < 0 then Exit;
      Curves[I][J] := FState.Edges[Edge].Curve;
      Append(Corner, Edge);
      if Length(Old[Edge]) < 2 then IsBody := False;
    end;
  end;

  { The first station }
  IsMoved := False;
  if Path.Closed then
  begin
    Side := Bend(Ways[N - 1], Ways[0]);
    if Length3(Side) = 0 then Exit;
    Stations[0] := Moved(Stations[0], Ways[0], P[0], Side);
  end
  else if not IsBody and ((Abs(Dot3(Sub3(P[0], Middle), Normal)) > SamePlane) or
    (Abs(Dot3(Ways[0], Normal)) < 1 - 1e-9)) then
  begin
    { It goes to the beginning of the path, and stands at a right angle to it. }
    IsMoved := True;
    Stations[0] := Moved(Stations[0], Ways[0], P[0], Ways[0]);
  end;
  for I := 1 to N - 1 do
  begin
    Side := Ways[I - 1];
    if I <= High(Ways) then
      Side := Bend(Ways[I - 1], Ways[I]);
    if Length3(Side) = 0 then Exit;
    Stations[I] := Moved(Stations[I - 1], Ways[I - 1], P[I], Side);
  end;
  { Around a path that is not flat a face can come back turned. }
  if Path.Closed then
  begin
    Side := Bend(Ways[N - 1], Ways[0]);
    for I := 0 to High(Loops) do
      for J := 0 to High(Loops[I]) do
        if Length3(Sub3(Along(Stations[N - 1][I][J], Ways[N - 1], P[0], Side),
          Stations[0][I][J])) > SamePlane then Exit;
  end;
  Result := True;

  { Into the body of the face it cuts. }
  Outside := 1;
  if IsBody then
  begin
    Size := Turned;
    if Path.Closed then
    begin
      Size := Dot3(Sub3(Scale3(Add3(P[0], P[1]), 0.5), Middle), Normal);
      if Abs(Size) <= SamePlane then Size := Turned;
    end;
    if Size < 0 then Outside := -1;
  end;

  Loose := nil;
  Free := nil;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and (Length(Old[I]) = 0) then
    begin
      SetLength(Loose, Length(Loose) + 1);
      Loose[High(Loose)].A := FState.Points[FState.Edges[I].A];
      Loose[High(Loose)].B := FState.Points[FState.Edges[I].B];
    end
    else if not FState.Edges[I].Dead and (Length(Old[I]) = 1) and (Old[I][0] <> Face) then
    begin
      SetLength(Free, Length(Free) + 1);
      Free[High(Free)].A := FState.Points[FState.Edges[I].A];
      Free[High(Free)].B := FState.Faces[Old[I][0]].Normal;
    end;

  if Path.Closed then
  begin
    if not IsBody then
      FState.Faces[Face].Dead := True;
  end
  else if IsBody or IsMoved then
    FState.Faces[Face].Dead := True
  else if Turned > 0 then
  begin
    { It becomes the back side. }
    FState.Faces[Face].Normal := Scale3(Normal, -1);
    FState.Faces[Face].Loops := Reversed(Loops);
  end;

  { Its own outline would stay as a line on a round surface. }
  if FState.Faces[Face].Dead and not IsBody then
    for I := 0 to High(Corner) do
      if Length(Old[Corner[I]]) = 1 then
        FState.Edges[Corner[I]].Dead := True;

  FTouched := nil;
  { Around the face at each station }
  for I := 0 to N - 1 do
  begin
    if (I = 0) and not Path.Closed and not IsMoved then Continue;
    K := I - 1;
    if K < 0 then K := High(Ways);
    Soft := (Path.Closed or ((I > 0) and (I < N - 1))) and (Rows[I] > 0) and
      (Rows[I] = Rows[K]);
    for L := 0 to High(Loops) do
    begin
      Curve := 0;
      for J := 0 to High(Loops[L]) do
      begin
        if (J = 0) or (Curves[L][J] <> Curves[L][J - 1]) then
          Curve := NewCurve(Curves[L][J]);
        if ((I > High(Ways)) or Stays(I, L, J)) and
          ((I = 0) and not Path.Closed or Stays(K, L, J)) then Continue;
        if Soft then
          AddEdge(Stations[I][L][J], Stations[I][L][(J + 1) mod Length(Loops[L])], 0, True)
        else
          AddEdge(Stations[I][L][J], Stations[I][L][(J + 1) mod Length(Loops[L])], Curve);
      end;
    end;
  end;
  { Along the path }
  for L := 0 to High(Loops) do
    for J := 0 to High(Loops[L]) do
    begin
      K := J - 1;
      if K < 0 then K := High(Loops[L]);
      Soft := (Curves[L][J] > 0) and (Curves[L][J] = Curves[L][K]);
      Curve := 0;
      for I := 0 to High(Ways) do
      begin
        if (I = 0) or (Rows[I] <> Rows[I - 1]) then
          Curve := NewCurve(Rows[I]);
        if Soft then
          AddEdge(Stations[I][L][J], Stations[After(I)][L][J], 0, True)
        else
          AddEdge(Stations[I][L][J], Stations[After(I)][L][J], Curve);
      end;
    end;

  Change.Used := True;
  Change.Paint := WallPaint(Paint);
  SetLength(Change.Loops, 1);
  SetLength(Change.Loops[0], 4);
  for I := 0 to High(Ways) do
    for L := 0 to High(Loops) do
      for J := 0 to High(Loops[L]) do
      begin
        if Stays(I, L, J) then Continue;
        K := (J + 1) mod Length(Loops[L]);
        Change.Loops[0][0] := Stations[I][L][J];
        Change.Loops[0][1] := Stations[I][L][K];
        Change.Loops[0][2] := Stations[After(I)][L][K];
        Change.Loops[0][3] := Stations[After(I)][L][J];
        Side := Normalize3(Cross3(Sub3(Stations[I][L][K], Stations[I][L][J]), Ways[I]));
        if Length3(Side) < 0.5 then Continue;
        Change.Normal := Scale3(Side, Turned * Outside);
        ChooseRule(Stations[I][L][J], Side);
        ResolvePlane(Stations[I][L][J], Side, nil, Change);
      end;
  if not Path.Closed then
  begin
    Change.Paint := Paint;
    if IsMoved then
    begin
      Change.Loops := Stations[0];
      Change.Normal := Scale3(Ways[0], -1);
      ChooseRule(P[0], Ways[0]);
      ResolvePlane(P[0], Ways[0], nil, Change);
    end;
    Cap := Ways[High(Ways)];
    Change.Loops := Stations[N - 1];
    Change.Normal := Scale3(Cap, Outside);
    ChooseRule(P[N - 1], Cap);
    ResolvePlane(P[N - 1], Cap, nil, Change);
  end;

  { Edges that no longer separate anything }
  New := System.Copy(FTouched);
  for I := 0 to High(Corner) do
    if not Has(New, Corner[I]) then Append(New, Corner[I]);
  for I := 0 to High(New) do
    if not FState.Edges[New[I]].Dead and (Length(FacesAt(New[I])) = 2) then
      MergeAlike(New[I]);
  Old := AllFacesAt;
  Points := nil;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and (Length(Old[I]) = 0) and
      not WasLoose(FState.Points[FState.Edges[I].A], FState.Points[FState.Edges[I].B]) then
    begin
      FState.Edges[I].Dead := True;
      Append(New, I);
    end;
  for I := 0 to High(New) do
  begin
    if not Has(Points, FState.Edges[New[I]].A) then Append(Points, FState.Edges[New[I]].A);
    if not Has(Points, FState.Edges[New[I]].B) then Append(Points, FState.Edges[New[I]].B);
  end;
  HealPoints(Points);
end;

procedure TSketchModel.OffsetFace(Face: Integer; Distance: Double);
var
  Way: TSketchPath;
  I, N, Edge: Integer;
begin
  Way.Points := FaceVectors(Face);
  Way.Curves := nil;
  Way.Closed := True;
  N := Length(Way.Points);
  for I := 0 to N - 1 do
  begin
    Edge := EdgeBetween(FState.Faces[Face].Loops[0][I], FState.Faces[Face].Loops[0][(I + 1) mod N]);
    if Edge >= 0 then Append(Way.Curves, FState.Edges[Edge].Curve) else Append(Way.Curves, 0);
  end;
  OffsetPath(Way, FState.Faces[Face].Normal, Distance);
end;

procedure TSketchModel.OffsetPath(const Way: TSketchPath; const Normal: TVector3;
  Distance: Double);
type
  TPart = record
    A, B: TVector3;
    Side: Integer;
    Used: Boolean;
  end;

  TArc = record
    Used: Boolean;
    Center, Up: TVector3;
  end;
var
  P, Path: TVectors;
  { The curve that each side belongs to }
  Curves: TIndexes;
  Arcs: array of TArc;
  { How far each side goes }
  Ways: array of Double;
  Parts: array of TPart;
  Loop: TIndexes;
  I, J, N, First, Before, Curve: Integer;
  Inner1, Inner2, Start: TVector3;
  Reach: Double;
  Turned: Boolean;

  { Finds the sides that belong to a circle or an arc }
  procedure FindArcs;
  var
    Q: TVectors;
    I, J: Integer;
    Radius: Double;
  begin
    Arcs := nil;
    SetLength(Arcs, N);
    for I := 0 to High(Curves) do
    begin
      if Curves[I] <= 0 then Continue;
      if (I > 0) and (Curves[I] = Curves[I - 1]) then
      begin
        Arcs[I] := Arcs[I - 1];
        Continue;
      end;
      Q := nil;
      for J := 0 to High(Curves) do
        if Curves[J] = Curves[I] then
        begin
          SetLength(Q, Length(Q) + 2);
          Q[High(Q) - 1] := P[J];
          Q[High(Q)] := P[(J + 1) mod N];
        end;
      if (Length(Q) < 4) or not CircleThrough(Q[0], Q[Length(Q) div 3],
        Q[Length(Q) * 2 div 3 + 1], Arcs[I].Center, Arcs[I].Up) then Continue;
      Radius := Length3(Sub3(Q[0], Arcs[I].Center));
      Arcs[I].Used := True;
      for J := 1 to High(Q) do
        if Abs(Length3(Sub3(Q[J], Arcs[I].Center)) - Radius) > Radius * 1e-3 then
          Arcs[I].Used := False;
    end;
  end;

  { Where a side goes at one of its corners. An arc goes along its circle there. }
  function WayAt(Side, Corner: Integer): TVector3;
  var
    Along: TVector3;
  begin
    Along := Normalize3(Sub3(P[(Side + 1) mod N], P[Side]));
    if not Arcs[Side].Used then Exit(Along);
    Result := Normalize3(Cross3(Arcs[Side].Up, Sub3(P[Corner], Arcs[Side].Center)));
    if Dot3(Result, Along) < 0 then Result := Scale3(Result, -1);
  end;

  { An arc stays one with another radius only when what comes before and after it goes the
    same way at its ends. If not, each of its sides goes as far as any other. }
  procedure DropCutArcs;
  var
    Cut: TIndexes;
    I, Before: Integer;
  begin
    Cut := nil;
    for I := 0 to High(Curves) do
    begin
      Before := (I + N - 1) mod N;
      if not Way.Closed and (I = 0) or (Curves[I] = Curves[Before]) and (Curves[I] <> 0) or
        not (Arcs[I].Used or Arcs[Before].Used) or
        (Dot3(WayAt(Before, I), WayAt(I, I)) > 0.9999) then Continue;
      Append(Cut, Curves[I]);
      Append(Cut, Curves[Before]);
    end;
    for I := 0 to High(Curves) do
      if Has(Cut, Curves[I]) then Arcs[I].Used := False;
  end;

  { The corners of an arc go the whole distance, and its sides less. }
  function WayOf(Side: Integer): Double;
  begin
    Result := Distance;
    if Arcs[Side].Used then
      Result := Distance * Length3(Sub3(Scale3(Add3(P[Side], P[(Side + 1) mod N]), 0.5),
        Arcs[Side].Center)) / Length3(Sub3(P[Side], Arcs[Side].Center));
  end;

  { Where an end of an open path goes }
  function EndMoved(Side, Corner: Integer): TVector3;
  var
    Inner, Aside: TVector3;
  begin
    Inner := Cross3(Normal, Normalize3(Sub3(P[Side + 1], P[Side])));
    if Arcs[Side].Used then
    begin
      Aside := Normalize3(Sub3(P[Corner], Arcs[Side].Center));
      if Dot3(Aside, Inner) < 0 then Aside := Scale3(Aside, -1);
      Inner := Aside;
    end;
    Result := Add3(P[Corner], Scale3(Inner, Distance));
  end;

  { Where the sides at a corner meet when both have gone their ways }
  function Moved(const P, Inner1, Inner2: TVector3; Way1, Way2: Double): TVector3;
  var
    Along, Across, Extra: Double;
  begin
    Along := Dot3(Inner1, Inner2);
    if 1 + Along < 5e-7 then Exit(Add3(P, Scale3(Inner1, Way1)));
    Across := 1 - Sqr(Along);
    Extra := 0;
    if Across > 1e-9 then Extra := (Way1 - Way2) / Across;
    Result := Add3(P, Add3(Scale3(Inner1, Way2 / (1 + Along) + Extra),
      Scale3(Inner2, Way1 / (1 + Along) - Extra)));
  end;

  { Where two sides cross, from 0 to 1 along the first one }
  function Crosses(I, J: Integer; out Place: Double): Boolean;
  var
    D1, D2, R: TVector3;
    Down, Other, Near: Double;
  begin
    Result := False;
    Place := 0;
    D1 := Sub3(Path[(I + 1) mod N], Path[I]);
    D2 := Sub3(Path[(J + 1) mod N], Path[J]);
    R := Sub3(Path[J], Path[I]);
    Down := Dot3(Cross3(D1, D2), Normal);
    if Abs(Down) <= 1e-9 * Length3(D1) * Length3(D2) then Exit;
    Place := Dot3(Cross3(R, D2), Normal) / Down;
    Other := Dot3(Cross3(R, D1), Normal) / Down;
    { It can also end on the first one, where two sides come to lie on each other. }
    Near := SamePoint / Length3(D2);
    Result := (Place > 0) and (Place < 1) and (Other > -Near) and (Other < 1 + Near);
  end;

  { How often the new outline goes around a point }
  function Turns(const Q: TVector3): Integer;
  var
    I: Integer;
    A, B: TVector3;
    U, V: TVector3;
    Aside: Double;
  begin
    Result := 0;
    PlaneAxes(Normal, U, V);
    for I := 0 to N - 1 do
    begin
      A := Sub3(Path[I], Q);
      B := Sub3(Path[(I + 1) mod N], Q);
      if (Dot3(A, V) <= 0) = (Dot3(B, V) <= 0) then Continue;
      Aside := Dot3(Cross3(A, B), Normal);
      if (Dot3(A, V) <= 0) and (Aside > 0) then
        Inc(Result)
      else if (Dot3(A, V) > 0) and (Aside < 0) then
        Dec(Result);
    end;
  end;

  function FromFace(const Q: TVector3): Double;
  var
    I: Integer;
    Way: TVector3;
  begin
    Result := MaxDouble;
    for I := 0 to N - 1 do
    begin
      Way := Sub3(P[(I + 1) mod N], P[I]);
      Result := Min(Result, Length3(Sub3(Q, Add3(P[I], Scale3(Way,
        EnsureRange(Dot3(Sub3(Q, P[I]), Way) / Dot3(Way, Way), 0, 1))))));
    end;
  end;

  { The parts of a side between the places where others cross it. Only those stay that have
    the new face at one side, and that are far enough from the old outline. }
  procedure AddParts(Side: Integer);
  var
    Places: array of Double;
    I, J, Count: Integer;
    Place: Double;
    Way, Middle, Aside: TVector3;
  begin
    Places := [0, 1];
    for I := 0 to N - 1 do
      if (I <> Side) and Crosses(Side, I, Place) then
      begin
        J := High(Places);
        while Places[J - 1] > Place do Dec(J);
        Insert(Place, Places, J);
      end;
    Way := Sub3(Path[(Side + 1) mod N], Path[Side]);
    if Length3(Way) <= SamePoint then Exit;
    Aside := Scale3(Normalize3(Cross3(Normal, Way)), SamePoint);
    for I := 1 to High(Places) do
    begin
      if (Places[I] - Places[I - 1]) * Length3(Way) <= SamePoint then Continue;
      Middle := Add3(Path[Side], Scale3(Way, (Places[I] + Places[I - 1]) / 2));
      if (Turns(Add3(Middle, Aside)) <= 0) or (Turns(Sub3(Middle, Aside)) > 0) or
        (FromFace(Middle) < Reach) then Continue;
      Count := Length(Parts);
      SetLength(Parts, Count + 1);
      Parts[Count].A := Add3(Path[Side], Scale3(Way, Places[I - 1]));
      Parts[Count].B := Add3(Path[Side], Scale3(Way, Places[I]));
      Parts[Count].Side := Side;
      Parts[Count].Used := False;
    end;
  end;

  { The part that goes on where another one ends, best of the same side, or -1 }
  function Next(Part: Integer): Integer;
  var
    I: Integer;
  begin
    Result := -1;
    for I := 0 to High(Parts) do
      if not Parts[I].Used and (Length3(Sub3(Parts[I].A, Parts[Part].B)) <= SamePoint * 5) then
        if Parts[I].Side = Parts[Part].Side then
          Exit(I)
        else if Result < 0 then
          Result := I;
  end;

begin
  if Abs(Distance) <= SamePoint then Exit;
  P := Way.Points;
  N := Length(P);
  Path := nil;
  Curves := Way.Curves;
  SetLength(Path, N);
  FindArcs;
  DropCutArcs;
  Ways := nil;
  SetLength(Ways, N);
  for I := 0 to High(Curves) do
    Ways[I] := WayOf(I);
  for I := 0 to N - 1 do
  begin
    Before := (I + N - 1) mod N;
    Inner1 := Cross3(Normal, Normalize3(Sub3(P[I], P[Before])));
    Inner2 := Cross3(Normal, Normalize3(Sub3(P[(I + 1) mod N], P[I])));
    if Way.Closed or (I > 0) and (I < N - 1) then
      Path[I] := Moved(P[I], Inner1, Inner2, Ways[Before], Ways[I])
    else if I = 0 then
      Path[I] := EndMoved(0, 0)
    else
      Path[I] := EndMoved(N - 2, N - 1);
  end;

  if not Way.Closed then
  begin
    { A side that would be turned around has no place any more. }
    for I := 0 to N - 2 do
      if Dot3(Sub3(Path[I + 1], Path[I]), Sub3(P[I + 1], P[I])) <= 0 then Exit;
    FTouched := nil;
    Curve := 0;
    for I := 0 to N - 2 do
    begin
      if (I = 0) or (Curves[I] <> Curves[I - 1]) then Curve := NewCurve(Curves[I]);
      AddEdge(Path[I], Path[I + 1], Curve);
    end;
    CloseFaces;
    Exit;
  end;

  Turned := False;
  Reach := Abs(Distance);
  for I := 0 to N - 1 do
  begin
    J := (I + 1) mod N;
    if Dot3(Sub3(Path[J], Path[I]), Sub3(P[J], P[I])) <= 0 then Turned := True;
    Inner1 := Cross3(Normal, Normalize3(Sub3(P[J], P[I])));
    Reach := Min(Reach, Abs(Dot3(Sub3(Path[I], P[I]), Inner1)));
    Reach := Min(Reach, Abs(Dot3(Sub3(Path[J], P[J]), Inner1)));
  end;
  { Corners are round for the distance, but the new outline has them sharp. }
  Reach := Reach * 0.999;
  Parts := nil;
  for I := 0 to N - 1 do
    AddParts(I);
  if Turned and (Length(Parts) < 3) then Exit;

  FTouched := nil;
  for First := 0 to High(Parts) do
  begin
    if Parts[First].Used then Continue;
    Loop := nil;
    I := First;
    Start := Parts[I].A;
    repeat
      Parts[I].Used := True;
      { What others cross is one again where it goes on. }
      if (Loop <> nil) and (Parts[I].Side = Parts[Loop[High(Loop)]].Side) then
        Parts[Loop[High(Loop)]].B := Parts[I].B
      else
        Append(Loop, I);
      if Length3(Sub3(Parts[I].B, Start)) <= SamePoint * 5 then Break;
      I := Next(I);
    until I < 0;
    if I < 0 then Continue;
    if (Length(Loop) > 1) and (Parts[Loop[0]].Side = Parts[Loop[High(Loop)]].Side) then
    begin
      Parts[Loop[0]].A := Parts[Loop[High(Loop)]].A;
      SetLength(Loop, High(Loop));
    end;
    if Length(Loop) < 3 then Continue;
    { It begins where a curve does, so that each one gets only one number. }
    N := Length(Loop);
    J := 0;
    for I := 0 to N - 1 do
      if Curves[Parts[Loop[I]].Side] <> Curves[Parts[Loop[(I + N - 1) mod N]].Side] then J := I;
    Curve := 0;
    Before := 0;
    for I := 0 to N - 1 do
      with Parts[Loop[(I + J) mod N]] do
      begin
        if (I = 0) or (Curves[Side] <> Before) then
          Curve := NewCurve(Curves[Side]);
        Before := Curves[Side];
        AddEdge(A, B, Curve);
      end;
    N := Length(P);
  end;
  CloseFaces;
end;

{ Erasing }

procedure TSketchModel.EraseFace(Face: Integer);
begin
  FState.Faces[Face].Dead := True;
end;

procedure TSketchModel.EraseEdge(Edge: Integer);
var
  Beside, Points: TIndexes;
  Origins, Normals: TVectors;
  I, J: Integer;
  Stays: Boolean;

  { Whether the edge is only at a hole of a face }
  function AtHole(Face: Integer): Boolean;
  var
    J, A, B: Integer;
  begin
    for J := 0 to High(FState.Faces[Face].Loops[0]) do
    begin
      A := FState.Faces[Face].Loops[0][J];
      B := FState.Faces[Face].Loops[0][(J + 1) mod Length(FState.Faces[Face].Loops[0])];
      if (A = FState.Edges[Edge].A) and (B = FState.Edges[Edge].B) or
        (A = FState.Edges[Edge].B) and (B = FState.Edges[Edge].A) then Exit(False);
    end;
    Result := True;
  end;

begin
  if FState.Edges[Edge].Dead then Exit;
  Beside := FacesAt(Edge);
  if (Length(Beside) = 2) then
    MergeFaces(Edge);
  if not FState.Edges[Edge].Dead then
  begin
    Origins := nil;
    Normals := nil;
    for I := 0 to High(Beside) do
    begin
      { The hole closes, and the face stays. }
      Stays := AtHole(Beside[I]);
      { Two that go on into each other become one, whatever else stands at the edge. }
      for J := 0 to High(Beside) do
        if (I <> J) and (Length3(Cross3(FState.Faces[Beside[I]].Normal,
          FState.Faces[Beside[J]].Normal)) <= 1e-5) then
        begin
          Stays := True;
          if I < J then JoinPaint(Beside[I], Beside[J]);
        end;
      if Stays then
      begin
        Origins := Origins + [FState.Points[FState.Edges[Edge].A]];
        Normals := Normals + [FState.Faces[Beside[I]].Normal];
      end
      else
        FState.Faces[Beside[I]].Dead := True;
    end;
    FState.Edges[Edge].Dead := True;
    for I := 0 to High(Normals) do
      ResolvePlane(Origins[I], Normals[I], nil, NoChange);
  end;
  Points := nil;
  Append(Points, FState.Edges[Edge].A);
  Append(Points, FState.Edges[Edge].B);
  HealPoints(Points);
end;

procedure TSketchModel.JoinEdges(Count: Integer);
var
  Points: TIndexes;
  I: Integer;
begin
  Points := nil;
  SetLength(Points, Count);
  for I := 0 to High(Points) do
    Points[I] := I;
  HealPoints(Points);
end;

procedure TSketchModel.EraseSelected;
var
  I, Left: Integer;
begin
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then
      FState.Faces[I].Dead := True;
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected then
      EraseEdge(I);
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Locked then
      FState.Places[I].Dead := True;
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected then EraseGuide(I);
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected then EraseSize(I);
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected then EraseSection(I);
  Left := 0;
  for I := 0 to DrawingCount - 1 do
    if not FState.Drawings[I].Selected then
    begin
      if Left < I then
        FState.Drawings[Left] := FState.Drawings[I];
      Inc(Left);
    end;
  SetLength(FState.Drawings, Left);
end;

{ Drawings to be traced }

function TSketchModel.DrawingCount: Integer;
begin
  Result := Length(FState.Drawings);
end;

function TSketchModel.GetDrawing(Index: Integer): TSketchDrawing;
begin
  Result := FState.Drawings[Index];
end;

procedure TSketchModel.AddDrawing(const Drawing: TSketchDrawing);
begin
  SetLength(FState.Drawings, DrawingCount + 1);
  FState.Drawings[DrawingCount - 1] := Drawing;
end;

procedure TSketchModel.ScaleDrawing(Index: Integer; const Center: TVector3; Factor: Double);
begin
  with FState.Drawings[Index] do
  begin
    Origin := Add3(Center, Scale3(Sub3(Origin, Center), Factor));
    Across := Scale3(Across, Factor);
    Up := Scale3(Up, Factor);
  end;
end;

procedure TSketchModel.HideDrawings;
var
  I: Integer;
  Any: Boolean;
begin
  Any := False;
  for I := 0 to DrawingCount - 1 do
    Any := Any or FState.Drawings[I].Selected;
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected or not Any then
    begin
      FState.Drawings[I].Hidden := True;
      FState.Drawings[I].Selected := False;
    end;
end;

procedure TSketchModel.ShowDrawings;
var
  I: Integer;
begin
  for I := 0 to DrawingCount - 1 do
    FState.Drawings[I].Hidden := False;
end;

procedure TSketchModel.SelectDrawing(Index: Integer; Value: Boolean);
begin
  FState.Drawings[Index].Selected := Value;
  Inc(FRevision);
end;

function TSketchModel.DrawingAt(const Ray: TRay3; out Distance: Double): Integer;
var
  I: Integer;
  Way: Double;
begin
  Result := -1;
  Distance := MaxDouble;
  for I := 0 to DrawingCount - 1 do
    if not FState.Drawings[I].Hidden and RayMeetsDrawing(Ray, FState.Drawings[I], Way) and
      (Way < Distance) then
    begin
      Distance := Way;
      Result := I;
    end;
end;

procedure IncludeDrawing(var Box: TBox3; const Drawing: TSketchDrawing);
begin
  Box.Include(Drawing.Origin);
  Box.Include(DrawingPoint(Drawing, Drawing.Width, 0));
  Box.Include(DrawingPoint(Drawing, 0, Drawing.Height));
  Box.Include(DrawingPoint(Drawing, Drawing.Width, Drawing.Height));
end;

function TSketchModel.DrawingBox: TBox3;
var
  I: Integer;
begin
  Result.Clear;
  for I := 0 to DrawingCount - 1 do
    if not FState.Drawings[I].Hidden then
      IncludeDrawing(Result, FState.Drawings[I]);
end;

{ Moving }

function TSketchModel.SelectedPoints: TIndexes;
var
  Marks: array of Boolean;
  I, J, K: Integer;
begin
  Marks := nil;
  SetLength(Marks, PointCount);
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected and not FState.Edges[I].Dead then
    begin
      Marks[FState.Edges[I].A] := True;
      Marks[FState.Edges[I].B] := True;
    end;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected and not FState.Faces[I].Dead then
      for J := 0 to High(FState.Faces[I].Loops) do
        for K := 0 to High(FState.Faces[I].Loops[J]) do
          Marks[FState.Faces[I].Loops[J][K]] := True;
  Result := nil;
  for I := 0 to High(Marks) do
    if Marks[I] then Append(Result, I);
end;

{ Gives faces their new normal. One that is no longer flat folds. Before has the places of the
  points until now, because it folds as if they were still there. }
procedure TSketchModel.FixFaces(const Moved: array of Boolean; const Before: TVectors);
var
  I, J, K, N, Count, Alone: Integer;
  Touched, Flat: Boolean;
  Normal: TVector3;
  Loop: TIndexes;
  Loops: TLoops;
  Old: TSketchFace;
  Parts: TArray<TFoldLoops>;

  { Where the face folds now, with its corners as numbers of points }
  function FoldFace: TArray<TFoldLoops>;
  var
    Numbers, Counts, T: TIndexes;
    Places, OldPlaces: TVectors;
    HasMoved: array of Boolean;
    L, M, P: Integer;
  begin
    Numbers := nil;
    Counts := nil;
    for L := 0 to High(Old.Loops) do
    begin
      Append(Counts, Length(Old.Loops[L]));
      for M := 0 to High(Old.Loops[L]) do Append(Numbers, Old.Loops[L][M]);
    end;
    Places := nil;
    HasMoved := nil;
    OldPlaces := nil;
    SetLength(Places, Length(Numbers));
    SetLength(OldPlaces, Length(Numbers));
    SetLength(HasMoved, Length(Numbers));
    for L := 0 to High(Numbers) do
    begin
      Places[L] := FState.Points[Numbers[L]];
      OldPlaces[L] := Before[Numbers[L]];
      { All folds go to a corner only when it was moved alone, not with an edge. }
      HasMoved[L] := (Alone = 1) and Moved[Numbers[L]];
    end;
    T := TIndexes(FoldTriangles(OldPlaces, Counts, Old.Normal, HasMoved));
    if T = nil then
    begin
      T := Triangulate(I);
      for L := 0 to High(T) do
      begin
        P := T[L];
        for M := 0 to High(Numbers) do
          if Numbers[M] = P then T[L] := M;
      end;
    end;
    Result := FlatParts(Places, TArray<Integer>(T), SamePlane / 2);
    for P := 0 to High(Result) do
      for L := 0 to High(Result[P]) do
        for M := 0 to High(Result[P][L]) do
          Result[P][L][M] := Numbers[Result[P][L][M]];
  end;

  procedure Link(A, B: Integer);
  var
    Edge: Integer;
  begin
    if EdgeBetween(A, B) >= 0 then Exit;
    { Not in one line with the next one: the new edge can move the array. }
    Edge := NewEdge(A, B, 0, False);
    FState.Edges[Edge].Smooth := False;
  end;

begin
  Alone := 0;
  for I := 0 to High(Moved) do
    if Moved[I] then Inc(Alone);
  Count := FaceCount;
  for I := 0 to Count - 1 do
  begin
    if FState.Faces[I].Dead then Continue;
    Touched := False;
    for J := 0 to High(FState.Faces[I].Loops) do
      for K := 0 to High(FState.Faces[I].Loops[J]) do
        if Moved[FState.Faces[I].Loops[J][K]] then Touched := True;
    if not Touched then Continue;
    Loop := FState.Faces[I].Loops[0];
    Normal := Vector3(0, 0, 0);
    N := Length(Loop);
    for J := 0 to N - 1 do
      Normal := Add3(Normal, Cross3(Sub3(FState.Points[Loop[J]], FState.Points[Loop[0]]),
        Sub3(FState.Points[Loop[(J + 1) mod N]], FState.Points[Loop[0]])));
    if Length3(Normal) <= SamePoint * SamePoint then
    begin
      { Nothing is left of it. }
      FState.Faces[I].Dead := True;
      Continue;
    end;
    Normal := Normalize3(Normal);
    Old := FState.Faces[I];
    FState.Faces[I].Normal := Normal;
    Flat := True;
    for J := 0 to High(FState.Faces[I].Loops) do
      for K := 0 to High(FState.Faces[I].Loops[J]) do
        if Abs(Dot3(Sub3(FState.Points[FState.Faces[I].Loops[J][K]], FState.Points[Loop[0]]),
          Normal)) > SamePlane then Flat := False;
    if Flat then Continue;
    Parts := FoldFace;
    FState.Faces[I].Dead := True;
    for J := 0 to High(Parts) do
    begin
      Loops := nil;
      SetLength(Loops, Length(Parts[J]));
      Normal := Vector3(0, 0, 0);
      for K := 0 to High(Loops) do
      begin
        Loops[K] := TIndexes(Parts[J][K]);
        for N := 0 to High(Loops[K]) do
        begin
          Link(Loops[K][N], Loops[K][(N + 1) mod Length(Loops[K])]);
          if K = 0 then
            Normal := Add3(Normal, Cross3(Sub3(FState.Points[Loops[0][N]],
              FState.Points[Loops[0][0]]), Sub3(FState.Points[Loops[0][(N + 1) mod
              Length(Loops[0])]], FState.Points[Loops[0][0]])));
        end;
      end;
      AddFace(Loops, Normalize3(Normal), Old.Selected, Old.Paint);
    end;
  end;
end;

{ Joins moved points with others that they came to lie on }
procedure TSketchModel.WeldPoints(var Moved: TArray<Boolean>);
var
  Places: TIndexes;
  I, J, K, N, A, B: Integer;
  Loops: TLoops;
  Loop: TIndexes;
  Any: Boolean;
begin
  Places := nil;
  SetLength(Places, PointCount);
  Any := False;
  for I := 0 to High(Places) do
    Places[I] := I;
  for I := 0 to High(Moved) do
  begin
    if not Moved[I] then Continue;
    for J := 0 to High(Places) do
      if (J <> I) and (Places[J] = J) and
        (Length3(Sub3(FState.Points[I], FState.Points[J])) <= SamePoint) then
      begin
        Places[I] := J;
        Any := True;
        Break;
      end;
  end;
  for I := 0 to High(Places) do
    if Places[I] <> I then Moved[Places[I]] := True;
  if not Any then Exit;
  for I := 0 to EdgeCount - 1 do
  begin
    if FState.Edges[I].Dead then Continue;
    A := Places[FState.Edges[I].A];
    B := Places[FState.Edges[I].B];
    FState.Edges[I].Dead := True;
    if (A = B) or (EdgeBetween(A, B) >= 0) then Continue;
    FState.Edges[I].Dead := False;
    FState.Edges[I].A := A;
    FState.Edges[I].B := B;
  end;
  for I := 0 to FaceCount - 1 do
  begin
    if FState.Faces[I].Dead then Continue;
    Loops := nil;
    for J := 0 to High(FState.Faces[I].Loops) do
    begin
      Loop := nil;
      for K := 0 to High(FState.Faces[I].Loops[J]) do
      begin
        N := Places[FState.Faces[I].Loops[J][K]];
        if (Loop = nil) or (Loop[High(Loop)] <> N) then
          Append(Loop, N);
      end;
      while (Length(Loop) > 1) and (Loop[High(Loop)] = Loop[0]) do
        SetLength(Loop, Length(Loop) - 1);
      if Length(Loop) > 2 then
      begin
        SetLength(Loops, Length(Loops) + 1);
        Loops[High(Loops)] := Loop;
      end
      else if J = 0 then
        Break;
    end;
    if Loops = nil then
      FState.Faces[I].Dead := True
    else
      FState.Faces[I].Loops := Loops;
  end;
end;

type
  TPointChange = (pcMove, pcRotate, pcScale);

procedure ChangePoint(var P: TVector3; Kind: TPointChange; const A, B: TVector3; Angle: Double);
begin
  case Kind of
    pcMove: P := Add3(P, A);
    pcRotate: P := Add3(A, Rotate3(Sub3(P, A), B, Angle));
    pcScale: P := Vector3(A.X + (P.X - A.X) * B.X, A.Y + (P.Y - A.Y) * B.Y,
      A.Z + (P.Z - A.Z) * B.Z);
  end;
end;

{ All of space with it }
function ChangedPlace(Kind: TPointChange; const A, B: TVector3; Angle: Double): TPlace3;
begin
  Result := NoPlace3;
  ChangePoint(Result.Origin, Kind, A, B, Angle);
  ChangePoint(Result.X, Kind, A, B, Angle);
  ChangePoint(Result.Y, Kind, A, B, Angle);
  ChangePoint(Result.Z, Kind, A, B, Angle);
  Result.X := Sub3(Result.X, Result.Origin);
  Result.Y := Sub3(Result.Y, Result.Origin);
  Result.Z := Sub3(Result.Z, Result.Origin);
end;

{ To be compared with what comes after a change. Without dimensions nobody needs it. }
function OldContent(const State: TSketchState): TSketchContent;
begin
  Result := ContentOf(State);
  if State.Sizes = nil then Exit;
  Result.Points := System.Copy(State.Points);
  Result.Places := System.Copy(State.Places);
end;

procedure MarkPoints(const Points: TIndexes; Count: Integer; out Marks: TMarks);
var
  I: Integer;
begin
  Marks := nil;
  SetLength(Marks, Count);
  for I := 0 to High(Points) do
    Marks[Points[I]] := True;
end;

type
  { An arc of which only one end goes }
  TPulledArc = record
    Held, Fixed: Integer;
    { The points between the ends }
    Points: TIndexes;
  end;
  TPulledArcs = array of TPulledArc;

{ The curves that have a marked point: these are marked as a whole. The arcs that are only held
  at one end are not, but come in a list. }
procedure TakeCurves(const State: TSketchState; var Marks: TMarks; out Arcs: TPulledArcs);
var
  { The edges of all curves, those of one curve after another, and where each curve begins }
  Edges, Starts: TIndexes;
  { How many edges of the curve that is looked at end at a point }
  Counts: TIndexes;
  Whole: TMarks;
  Again: Boolean;
  I, N, Last: Integer;

  procedure Look(Curve: Integer);
  var
    Ends, Inner: TIndexes;
    J, K, Point, Held: Integer;
    HoldsInner: Boolean;
  begin
    Ends := nil;
    Inner := nil;
    Held := 0;
    HoldsInner := False;
    for J := Starts[Curve] to Starts[Curve + 1] - 1 do
    begin
      Inc(Counts[State.Edges[Edges[J]].A]);
      Inc(Counts[State.Edges[Edges[J]].B]);
    end;
    for J := Starts[Curve] to Starts[Curve + 1] - 1 do
      for K := 0 to 1 do
      begin
        Point := State.Edges[Edges[J]].A;
        if K = 1 then Point := State.Edges[Edges[J]].B;
        if Counts[Point] = 1 then
        begin
          Append(Ends, Point);
          if Marks[Point] then Inc(Held);
        end
        else if Counts[Point] > 1 then
        begin
          Append(Inner, Point);
          HoldsInner := HoldsInner or Marks[Point];
        end;
        Counts[Point] := 0;
      end;
    { What was a curve once and is in pieces now does not hold together. }
    if (Length(Ends) > 2) or not (HoldsInner or (Held > 0)) then Exit;
    if HoldsInner or (Held = Length(Ends)) then
    begin
      for J := 0 to High(Inner) do
        Marks[Inner[J]] := True;
      for J := 0 to High(Ends) do
        Marks[Ends[J]] := True;
      Whole[Curve] := True;
      Again := True;
      Exit;
    end;
    SetLength(Arcs, Length(Arcs) + 1);
    Arcs[High(Arcs)].Points := Inner;
    Arcs[High(Arcs)].Held := Ends[Ord(not Marks[Ends[0]])];
    Arcs[High(Arcs)].Fixed := Ends[Ord(Marks[Ends[0]])];
  end;

begin
  Arcs := nil;
  Last := 0;
  for I := 0 to High(State.Edges) do
    if not State.Edges[I].Dead then
      Last := Max(Last, Abs(State.Edges[I].Curve));
  if Last = 0 then Exit;
  { Polygons have numbers below zero. }
  Starts := nil;
  SetLength(Starts, 2 * Last + 3);
  for I := 0 to High(State.Edges) do
    if not State.Edges[I].Dead and (State.Edges[I].Curve <> 0) then
      Inc(Starts[State.Edges[I].Curve + Last + 2]);
  for I := 1 to High(Starts) do
    Inc(Starts[I], Starts[I - 1]);
  Edges := nil;
  SetLength(Edges, Starts[High(Starts)]);
  for I := 0 to High(State.Edges) do
    if not State.Edges[I].Dead and (State.Edges[I].Curve <> 0) then
    begin
      N := State.Edges[I].Curve + Last + 1;
      Edges[Starts[N]] := I;
      Inc(Starts[N]);
    end;
  Counts := nil;
  SetLength(Counts, Length(State.Points));
  Whole := nil;
  SetLength(Whole, 2 * Last + 1);
  { A curve can take another one along. }
  repeat
    Again := False;
    Arcs := nil;
    for I := 0 to High(Whole) do
      if not Whole[I] and (Starts[I + 1] > Starts[I]) then
        Look(I);
  until not Again;
end;

{ What Held does to an arc around its other end }
procedure PullArc(var State: TSketchState; const Arc: TPulledArc; const Old: TVector3);
var
  Before, After, Axis, P, Center: TVector3;
  I: Integer;
  Size, Angle: Double;
begin
  Center := State.Points[Arc.Fixed];
  Before := Sub3(Old, Center);
  After := Sub3(State.Points[Arc.Held], Center);
  if (Arc.Points = nil) or (Length3(Before) <= SamePoint) or (Length3(After) <= SamePoint) then
    Exit;
  Size := Length3(After) / Length3(Before);
  Axis := Cross3(Before, After);
  Angle := ArcTan2(Length3(Axis), Dot3(Before, After));
  { Half a turn is within the plane of the arc. }
  if Length3(Axis) <= 1e-9 * Length3(Before) * Length3(After) then
    Axis := Cross3(Before, Sub3(State.Points[Arc.Points[0]], Center));
  if Length3(Axis) > 0 then Axis := Normalize3(Axis);
  for I := 0 to High(Arc.Points) do
  begin
    P := Scale3(Sub3(State.Points[Arc.Points[I]], Center), Size);
    if Length3(Axis) > 0 then P := Rotate3(P, Axis, Angle);
    State.Points[Arc.Points[I]] := Add3(Center, P);
  end;
end;

{ Points go to new places, and the curves along with them. Rigid marks all that go as the change
  says, and Moved also those of the arcs that are pulled. }
procedure ChangePoints(var State: TSketchState; const Points: TIndexes; Kind: TPointChange;
  const A, B: TVector3; Angle: Double; out Rigid, Moved: TMarks);
var
  Arcs: TPulledArcs;
  Old: TVectors;
  I, J: Integer;
begin
  MarkPoints(Points, Length(State.Points), Rigid);
  TakeCurves(State, Rigid, Arcs);
  Old := nil;
  SetLength(Old, Length(Arcs));
  for I := 0 to High(Arcs) do
    Old[I] := State.Points[Arcs[I].Held];
  for I := 0 to High(Rigid) do
    if Rigid[I] then ChangePoint(State.Points[I], Kind, A, B, Angle);
  Moved := System.Copy(Rigid);
  for I := 0 to High(Arcs) do
  begin
    PullArc(State, Arcs[I], Old[I]);
    for J := 0 to High(Arcs[I].Points) do
      Moved[Arcs[I].Points[J]] := True;
  end;
end;

procedure TSketchModel.MoveSelected(const Way: TVector3);
var
  Rigid, Marks: TMarks;
  I: Integer;
  Old: TSketchContent;
  Before: TVectors;
begin
  Old := OldContent(FState);
  Before := System.Copy(FState.Points);
  ChangePoints(FState, SelectedPoints, pcMove, Way, Way, 0, Rigid, Marks);
  MovePlaces(ChangedPlace(pcMove, Way, Way, 0), Rigid);
  MoveNotes(Old, ChangedPlace(pcMove, Way, Way, 0));
  MoveSections(ChangedPlace(pcMove, Way, Way, 0), True);
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected then
      ChangePoint(FState.Drawings[I].Origin, pcMove, Way, Way, 0);
  FixFaces(Marks, Before);
  WeldPoints(Marks);
  FMoved := Marks;
end;

procedure TSketchModel.MovePoint(Point: Integer; const Way: TVector3);
var
  Rigid, Marks: TMarks;
  Old: TSketchContent;
  Before: TVectors;
begin
  Old := OldContent(FState);
  Before := System.Copy(FState.Points);
  ChangePoints(FState, [Point], pcMove, Way, Way, 0, Rigid, Marks);
  MoveNotes(Old, ChangedPlace(pcMove, Way, Way, 0));
  FixFaces(Marks, Before);
  WeldPoints(Marks);
  FMoved := Marks;
end;

procedure TSketchModel.PutPoints(const Points: TIndexes; const Places: TVectors);
var
  Marks: TMarks;
  Old: TSketchContent;
  Before: TVectors;
  I: Integer;
begin
  Old := OldContent(FState);
  Before := System.Copy(FState.Points);
  MarkPoints(Points, PointCount, Marks);
  for I := 0 to High(Points) do
    FState.Points[Points[I]] := Places[I];
  MoveNotes(Old, NoPlace3);
  FixFaces(Marks, Before);
  WeldPoints(Marks);
  FMoved := Marks;
end;

function TSketchModel.GoingWith(Points: TIndexes): TArray<Boolean>;
var
  Arcs: TPulledArcs;
  I, J: Integer;
begin
  if Points = nil then
    Points := SelectedPoints;
  MarkPoints(Points, PointCount, Result);
  TakeCurves(FState, Result, Arcs);
  for I := 0 to High(Arcs) do
    for J := 0 to High(Arcs[I].Points) do
      Result[Arcs[I].Points[J]] := True;
end;

function TSketchModel.WaysOf(Points: TIndexes; out Way: TVector3): Integer;
var
  Marks: TMarks;
  Arcs: TPulledArcs;
  I, J: Integer;
  Walls: Boolean;
  Along: TVector3;

  { Whether all of these are in one line, and its direction. A single point has none. }
  function InLine(const P: TIndexes; out Along: TVector3): Boolean;
  var
    L, Far: Integer;
    Size: Double;
  begin
    Along := Vector3(0, 0, 0);
    Result := True;
    Far := -1;
    Size := SamePoint;
    for L := 1 to High(P) do
      if Length3(Sub3(FState.Points[P[L]], FState.Points[P[0]])) > Size then
      begin
        Far := L;
        Size := Length3(Sub3(FState.Points[P[L]], FState.Points[P[0]]));
      end;
    if Far < 0 then Exit;
    Along := Normalize3(Sub3(FState.Points[P[Far]], FState.Points[P[0]]));
    for L := 1 to High(P) do
      if Length3(Cross3(Sub3(FState.Points[P[L]], FState.Points[P[0]]), Along)) > SamePlane then
        Exit(False);
  end;

  { Whether a face stays flat wherever these of its corners go }
  function CanTurn(Face: Integer): Boolean;
  var
    L, M: Integer;
    Going, Staying: TIndexes;
    Way1, Way2: TVector3;
  begin
    Going := nil;
    Staying := nil;
    for L := 0 to High(FState.Faces[Face].Loops) do
      for M := 0 to High(FState.Faces[Face].Loops[L]) do
        if Marks[FState.Faces[Face].Loops[L][M]] then
          Append(Going, FState.Faces[Face].Loops[L][M])
        else
          Append(Staying, FState.Faces[Face].Loops[L][M]);
    if (Going = nil) or (Staying = nil) then Exit(True);
    Result := InLine(Going, Way1) and InLine(Staying, Way2) and
      (Length3(Cross3(Way1, Way2)) < 1e-5);
  end;

  { The curves that go as a whole and have walls which stay behind at their other end. Those of
    an extrusion are all along one line, but not those of a cone. False when no curve is held.
    Two that are held along different lines go nowhere, and then Along is zero. }
  function HeldByWalls(out Along: TVector3): Boolean;
  var
    { For each edge: whether it has a wall }
    Walled: TMarks;
    { The curves of these edges, the line of their walls, and which have others as well }
    Curves: TIndexes;
    Lines: TVectors;
    Loose: TMarks;
    L, M, N, K, Edge, Curve: Integer;
    Loop: TIndexes;
    Way1, Way2: TVector3;
  begin
    Result := False;
    Along := Vector3(0, 0, 0);
    Walled := nil;
    SetLength(Walled, EdgeCount);
    Curves := nil;
    Lines := nil;
    Loose := nil;
    for K := 0 to FaceCount - 1 do
    begin
      if FState.Faces[K].Dead then Continue;
      for L := 0 to High(FState.Faces[K].Loops) do
      begin
        Loop := FState.Faces[K].Loops[L];
        N := Length(Loop);
        if N < 4 then Continue;
        for M := 0 to N - 1 do
        begin
          if Marks[Loop[M]] or not Marks[Loop[(M + 1) mod N]] or not Marks[Loop[(M + 2) mod N]]
            or Marks[Loop[(M + 3) mod N]] then Continue;
          Edge := EdgeBetween(Loop[(M + 1) mod N], Loop[(M + 2) mod N]);
          if (Edge < 0) or (FState.Edges[Edge].Curve = 0) then Continue;
          Way1 := Normalize3(Sub3(FState.Points[Loop[M]], FState.Points[Loop[(M + 1) mod N]]));
          Way2 := Normalize3(Sub3(FState.Points[Loop[(M + 3) mod N]],
            FState.Points[Loop[(M + 2) mod N]]));
          Walled[Edge] := True;
          Curve := High(Curves);
          while (Curve >= 0) and (Curves[Curve] <> FState.Edges[Edge].Curve) do Dec(Curve);
          if Curve < 0 then
          begin
            Curve := Length(Curves);
            Append(Curves, FState.Edges[Edge].Curve);
            Lines := Lines + [Way1];
            Loose := Loose + [False];
          end;
          Loose[Curve] := Loose[Curve] or (Length3(Cross3(Way1, Lines[Curve])) > 1e-5) or
            (Length3(Cross3(Way2, Lines[Curve])) > 1e-5);
        end;
      end;
    end;
    if Curves = nil then Exit;
    for K := 0 to EdgeCount - 1 do
      if not FState.Edges[K].Dead and (FState.Edges[K].Curve <> 0) and not Walled[K] then
        for Curve := 0 to High(Curves) do
          if Curves[Curve] = FState.Edges[K].Curve then Loose[Curve] := True;
    for Curve := 0 to High(Curves) do
    begin
      if Loose[Curve] then Continue;
      if not Result then
        Along := Lines[Curve]
      else if Length3(Cross3(Along, Lines[Curve])) > 1e-5 then
        Along := Vector3(0, 0, 0);
      Result := True;
    end;
  end;

begin
  Way := Vector3(0, 0, 0);
  Result := 3;
  if Points = nil then
    Points := SelectedPoints;
  MarkPoints(Points, PointCount, Marks);
  TakeCurves(FState, Marks, Arcs);
  Walls := HeldByWalls(Along);
  for I := 0 to High(Arcs) do
    for J := 0 to High(Arcs[I].Points) do
      Marks[Arcs[I].Points[J]] := True;
  for I := 0 to FaceCount - 1 do
  begin
    if FState.Faces[I].Dead or CanTurn(I) then Continue;
    case Result of
      3:
        begin
          Way := FState.Faces[I].Normal;
          Result := 2;
        end;
      2:
        if Length3(Cross3(Way, FState.Faces[I].Normal)) > 1e-5 then
        begin
          Way := Normalize3(Cross3(Way, FState.Faces[I].Normal));
          Result := 1;
        end;
      1:
        if Abs(Dot3(Way, FState.Faces[I].Normal)) > 1e-5 then
        begin
          Way := Vector3(0, 0, 0);
          Exit(0);
        end;
    end;
  end;
  { A face that goes only in part says more than the walls. }
  if Walls and (Result = 3) then
  begin
    Way := Along;
    Result := Ord(Length3(Way) > 0);
  end;
end;

procedure TSketchModel.RotateSelected(const Center, Axis: TVector3; Angle: Double);
var
  Around: TVector3;
  Rigid, Marks: TMarks;
  I: Integer;
  Old: TSketchContent;
  Before: TVectors;
begin
  Around := Normalize3(Axis);
  Old := OldContent(FState);
  Before := System.Copy(FState.Points);
  ChangePoints(FState, SelectedPoints, pcRotate, Center, Around, Angle, Rigid, Marks);
  MovePlaces(ChangedPlace(pcRotate, Center, Around, Angle), Rigid);
  MoveNotes(Old, ChangedPlace(pcRotate, Center, Around, Angle));
  MoveSections(ChangedPlace(pcRotate, Center, Around, Angle), True);
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected then
    begin
      ChangePoint(FState.Drawings[I].Origin, pcRotate, Center, Around, Angle);
      ChangePoint(FState.Drawings[I].Across, pcRotate, Vector3(0, 0, 0), Around, Angle);
      ChangePoint(FState.Drawings[I].Up, pcRotate, Vector3(0, 0, 0), Around, Angle);
    end;
  FixFaces(Marks, Before);
  WeldPoints(Marks);
  FMoved := Marks;
end;

procedure TSketchModel.ScaleSelected(const Center, Factors: TVector3);
var
  Factor: Double;
  Rigid, Marks: TMarks;
  I: Integer;
  Old: TSketchContent;
  Before: TVectors;

  function IsAllMoved(const Face: TSketchFace): Boolean;
  var
    J, K: Integer;
  begin
    Result := True;
    for J := 0 to High(Face.Loops) do
      for K := 0 to High(Face.Loops[J]) do
        Result := Result and Marks[Face.Loops[J][K]];
  end;

begin
  Old := OldContent(FState);
  Before := System.Copy(FState.Points);
  ChangePoints(FState, SelectedPoints, pcScale, Center, Factors, 0, Rigid, Marks);
  MovePlaces(ChangedPlace(pcScale, Center, Factors, 0), Rigid);
  MoveNotes(Old, ChangedPlace(pcScale, Center, Factors, 0));
  MoveSections(ChangedPlace(pcScale, Center, Factors, 0), True);
  { What is turned over still looks to the side where it did, and its outlines go the other
    way around. }
  if Factors.X * Factors.Y * Factors.Z < 0 then
    for I := 0 to FaceCount - 1 do
      if not FState.Faces[I].Dead and IsAllMoved(FState.Faces[I]) then
      begin
        FState.Faces[I].Loops := Reversed(FState.Faces[I].Loops);
        FState.Faces[I].Normal := Normalize3(PlaceNormal(
          ChangedPlace(pcScale, Center, Factors, 0), FState.Faces[I].Normal));
      end;
  { A plan keeps its proportions. }
  Factor := Factors.X;
  if Factor = 1 then Factor := Factors.Y;
  if Factor = 1 then Factor := Factors.Z;
  { It is not turned over either. }
  Factor := Abs(Factor);
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected then
      ScaleDrawing(I, Center, Factor);
  FixFaces(Marks, Before);
  WeldPoints(Marks);
  FMoved := Marks;
end;

procedure TSketchModel.Settle;
var
  Marks: TMarks;
  Moving, Others: TIndexes;
  Origins, Normals: TVectors;
  Around: TBox3;
  I, J: Integer;
  Again: Boolean;

  function IsMoved(Point: Integer): Boolean;
  begin
    Result := (Point < Length(Marks)) and Marks[Point];
  end;

  procedure Mark(Point: Integer);
  begin
    if Point >= Length(Marks) then
      SetLength(Marks, Point + 1);
    Marks[Point] := True;
  end;

  function IsNear(const P, Q: TVector3): Boolean;
  begin
    Result := (Min(P.X, Q.X) <= Around.Max.X + SamePoint) and
      (Max(P.X, Q.X) >= Around.Min.X - SamePoint) and
      (Min(P.Y, Q.Y) <= Around.Max.Y + SamePoint) and
      (Max(P.Y, Q.Y) >= Around.Min.Y - SamePoint) and
      (Min(P.Z, Q.Z) <= Around.Max.Z + SamePoint) and
      (Max(P.Z, Q.Z) >= Around.Min.Z - SamePoint);
  end;

  { Splits an edge at a point within it. The rest comes last in the list. }
  function Split(var List: TIndexes; Edge, Point: Integer): Boolean;
  var
    Place, Aside: Double;
  begin
    if (FState.Edges[Edge].A = Point) or (FState.Edges[Edge].B = Point) then Exit(False);
    Place := PlaceOnLine(FState.Points[Point], FState.Points[FState.Edges[Edge].A],
      FState.Points[FState.Edges[Edge].B], Aside);
    Result := (Place > 0) and (Place < 1) and (Aside <= SamePoint);
    if not Result then Exit;
    SplitEdge(Edge, Point);
    Append(List, EdgeCount - 1);
  end;

  { One of two edges between the same points }
  procedure DropDouble(Edge: Integer);
  var
    L: Integer;
  begin
    for L := 0 to High(Others) do
      if (Others[L] <> Edge) and not FState.Edges[Others[L]].Dead and
        (((FState.Edges[Others[L]].A = FState.Edges[Edge].A) and
        (FState.Edges[Others[L]].B = FState.Edges[Edge].B)) or
        ((FState.Edges[Others[L]].A = FState.Edges[Edge].B) and
        (FState.Edges[Others[L]].B = FState.Edges[Edge].A))) then
        FState.Edges[Edge].Dead := True;
  end;

  procedure Cross(First, Second: Integer);
  var
    D1, D2, R, M: TVector3;
    S, T, Size, Length2, Other, Denominator: Double;
    Point: Integer;
  begin
    if FState.Edges[First].Dead or FState.Edges[Second].Dead then Exit;
    Again := Split(Moving, First, FState.Edges[Second].A) or
      Split(Moving, First, FState.Edges[Second].B) or
      Split(Others, Second, FState.Edges[First].A) or
      Split(Others, Second, FState.Edges[First].B);
    if Again then Exit;
    if (FState.Edges[First].A = FState.Edges[Second].A) or
      (FState.Edges[First].A = FState.Edges[Second].B) or
      (FState.Edges[First].B = FState.Edges[Second].A) or
      (FState.Edges[First].B = FState.Edges[Second].B) then Exit;
    D1 := Sub3(FState.Points[FState.Edges[First].B], FState.Points[FState.Edges[First].A]);
    D2 := Sub3(FState.Points[FState.Edges[Second].B], FState.Points[FState.Edges[Second].A]);
    R := Sub3(FState.Points[FState.Edges[Second].A], FState.Points[FState.Edges[First].A]);
    Size := Dot3(D1, D1);
    Length2 := Dot3(D2, D2);
    Other := Dot3(D1, D2);
    Denominator := Size * Length2 - Other * Other;
    if Denominator <= 1e-12 * Size * Length2 then Exit;
    S := (Dot3(R, D1) * Length2 - Dot3(R, D2) * Other) / Denominator;
    T := (Dot3(R, D1) * Other - Dot3(R, D2) * Size) / Denominator;
    if (S <= 0) or (S >= 1) or (T <= 0) or (T >= 1) then Exit;
    M := Add3(FState.Points[FState.Edges[First].A], Scale3(D1, S));
    if Length3(Sub3(M, Add3(FState.Points[FState.Edges[Second].A], Scale3(D2, T)))) >
      SamePoint then Exit;
    Point := PointCount;
    SetLength(FState.Points, Point + 1);
    FState.Points[Point] := M;
    SplitEdge(First, Point);
    Append(Moving, EdgeCount - 1);
    SplitEdge(Second, Point);
    Append(Others, EdgeCount - 1);
  end;

  function InPlaneOf(Edge, Face: Integer): Boolean;
  var
    Origin: TVector3;
  begin
    Origin := FState.Points[FState.Faces[Face].Loops[0][0]];
    Result := (Abs(Dot3(Sub3(FState.Points[FState.Edges[Edge].A], Origin),
      FState.Faces[Face].Normal)) <= SamePlane) and
      (Abs(Dot3(Sub3(FState.Points[FState.Edges[Edge].B], Origin),
      FState.Faces[Face].Normal)) <= SamePlane);
  end;

  { Whether an edge is inside of a face, where it can cut it. After all the splits it is
    enough to look at its middle. }
  function IsWithin(Edge, Face: Integer): Boolean;
  var
    U, V, Origin: TVector3;
    Spot: TFlatPoint;
    Outline: TFlatPoints;
    L, M: Integer;

    function Flat(const P: TVector3): TFlatPoint;
    begin
      Result.X := Dot3(Sub3(P, Origin), U);
      Result.Y := Dot3(Sub3(P, Origin), V);
    end;

  begin
    Result := False;
    if not InPlaneOf(Edge, Face) or Has(FacesAt(Edge), Face) then Exit;
    Origin := FState.Points[FState.Faces[Face].Loops[0][0]];
    PlaneAxes(FState.Faces[Face].Normal, U, V);
    Spot := Flat(Scale3(Add3(FState.Points[FState.Edges[Edge].A],
      FState.Points[FState.Edges[Edge].B]), 0.5));
    for L := 0 to High(FState.Faces[Face].Loops) do
    begin
      Outline := nil;
      SetLength(Outline, Length(FState.Faces[Face].Loops[L]));
      for M := 0 to High(Outline) do
        Outline[M] := Flat(FState.Points[FState.Faces[Face].Loops[L][M]]);
      if IsInside(Spot, Outline) then Result := not Result;
    end;
  end;

  { Whether all corners of the outline are among the moved ones }
  function HasMoved(Face: Integer): Boolean;
  var
    L: Integer;
  begin
    for L := 0 to High(FState.Faces[Face].Loops[0]) do
      if not IsMoved(FState.Faces[Face].Loops[0][L]) then Exit(False);
    Result := True;
  end;

  { Two faces with the same outline }
  function IsSame(First, Second: Integer): Boolean;
  var
    L: Integer;
  begin
    Result := Length(FState.Faces[First].Loops[0]) = Length(FState.Faces[Second].Loops[0]);
    if not Result then Exit;
    for L := 0 to High(FState.Faces[First].Loops[0]) do
      if not Has(FState.Faces[Second].Loops[0], FState.Faces[First].Loops[0][L]) then
        Exit(False);
  end;

  { Whether something of the other side lies in the face }
  function IsCut(Face: Integer): Boolean;
  var
    L: Integer;
  begin
    Result := True;
    for L := 0 to High(Moving) do
      if not FState.Edges[Moving[L]].Dead and IsWithin(Moving[L], Face) then Exit;
    if HasMoved(Face) then
    begin
      for L := 0 to High(Others) do
        if not FState.Edges[Others[L]].Dead and IsWithin(Others[L], Face) then Exit;
      for L := 0 to FaceCount - 1 do
        if (L <> Face) and not FState.Faces[L].Dead and IsSame(Face, L) then Exit;
    end;
    Result := False;
  end;

  function IsKnown(Face: Integer): Boolean;
  var
    L: Integer;
  begin
    for L := 0 to High(Normals) do
      if (Length3(Cross3(Normals[L], FState.Faces[Face].Normal)) < 1e-5) and
        (Abs(Dot3(Sub3(FState.Points[FState.Faces[Face].Loops[0][0]], Origins[L]),
        Normals[L])) <= SamePlane) then Exit(True);
    Result := False;
  end;

begin
  Marks := FMoved;
  FMoved := nil;
  Moving := nil;
  Others := nil;
  Around.Clear;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and
      (IsMoved(FState.Edges[I].A) or IsMoved(FState.Edges[I].B)) then
    begin
      Append(Moving, I);
      Around.Include(FState.Points[FState.Edges[I].A]);
      Around.Include(FState.Points[FState.Edges[I].B]);
    end;
  if Moving = nil then Exit;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and not Has(Moving, I) and
      IsNear(FState.Points[FState.Edges[I].A], FState.Points[FState.Edges[I].B]) then
      Append(Others, I);
  { Both lists grow. What is new in them comes later. }
  I := 0;
  while I < Length(Moving) do
  begin
    J := 0;
    while J < Length(Others) do
    begin
      repeat
        Again := False;
        Cross(Moving[I], Others[J]);
      until not Again;
      Inc(J);
    end;
    DropDouble(Moving[I]);
    Inc(I);
  end;
  { The points between two moved ones moved as well. }
  for I := 0 to High(Moving) do
  begin
    Mark(FState.Edges[Moving[I]].A);
    Mark(FState.Edges[Moving[I]].B);
  end;
  Origins := nil;
  Normals := nil;
  for I := 0 to FaceCount - 1 do
    if not FState.Faces[I].Dead and IsCut(I) and not IsKnown(I) then
    begin
      SetLength(Origins, Length(Origins) + 1);
      SetLength(Normals, Length(Origins));
      Origins[High(Origins)] := FState.Points[FState.Faces[I].Loops[0][0]];
      Normals[High(Normals)] := FState.Faces[I].Normal;
    end;
  for I := 0 to High(Normals) do
    ResolvePlane(Origins[I], Normals[I], nil, NoChange);
end;

procedure TSketchModel.PutEdges(const Content: TSketchContent; const Way: TVector3;
  const Needed: array of Boolean);
var
  { Copies of circles get new numbers: pairs of the old and the new one. }
  Curves: array of TIndexes;
  I, J, K, N: Integer;
begin
  Curves := nil;
  FTouched := nil;
  for I := 0 to High(Content.Edges) do
  begin
    if not Needed[I] then Continue;
    N := 0;
    if Content.Edges[I].Curve <> 0 then
    begin
      for J := 0 to High(Curves) do
        if Curves[J][0] = Content.Edges[I].Curve then N := Curves[J][1];
      if N = 0 then
      begin
        N := NewCurve(Content.Edges[I].Curve);
        SetLength(Curves, Length(Curves) + 1);
        SetLength(Curves[High(Curves)], 2);
        Curves[High(Curves)][0] := Content.Edges[I].Curve;
        Curves[High(Curves)][1] := N;
      end;
    end;
    K := Length(FTouched);
    AddEdge(Add3(Content.Points[Content.Edges[I].A], Way),
      Add3(Content.Points[Content.Edges[I].B], Way), N, Content.Edges[I].Soft);
    for J := K to High(FTouched) do
    begin
      FState.Edges[FTouched[J]].Smooth := Content.Edges[I].Smooth;
      FState.Edges[FTouched[J]].Hidden := Content.Edges[I].Hidden;
      FState.Edges[FTouched[J]].HiddenIn := Content.Edges[I].HiddenIn;
      FState.Edges[FTouched[J]].Tag := Content.Edges[I].Tag;
      FState.Edges[FTouched[J]].Off := Content.Edges[I].Off;
      FState.Edges[FTouched[J]].Pattern := Content.Edges[I].Pattern;
      FState.Edges[FTouched[J]].Paint := Content.Edges[I].Paint;
    end;
  end;
end;

{ Adds something, or what is selected of it. What was added is selected then. }
procedure TSketchModel.Put(const Content: TSketchContent; const Way: TVector3;
  OnlySelected: Boolean);
var
  Needed: array of Boolean;
  Beside: TIndexLists;
  Moved, Back: TPlace3;
  Change: TPlaneChange;
  I, J, K, N: Integer;
begin
  for I := 0 to High(Content.Places) do
    if not Content.Places[I].Dead and (Content.Places[I].Selected or not OnlySelected) then
    begin
      SetLength(FState.Places, PlaceCount + 1);
      FState.Places[PlaceCount - 1] := Content.Places[I];
      FState.Places[PlaceCount - 1].Selected := True;
      FState.Places[PlaceCount - 1].Place.Origin := Add3(Content.Places[I].Place.Origin, Way);
    end;
  Moved := NoPlace3;
  Moved.Origin := Way;
  for I := 0 to High(Content.Guides) do
    if not Content.Guides[I].Dead and (Content.Guides[I].Selected or not OnlySelected) then
      SelectGuide(AddGuide(MovedGuide(Content.Guides[I], Moved)), True);
  for I := 0 to High(Content.Sizes) do
    if not Content.Sizes[I].Dead and (Content.Sizes[I].Selected or not OnlySelected) then
      SelectSize(AddSize(MovedSize(Content.Sizes[I], Moved)), True);
  { They do not cut at their new place. }
  for I := 0 to High(Content.Sections) do
    if not Content.Sections[I].Dead and (Content.Sections[I].Selected or not OnlySelected) then
    begin
      N := NewSectionNumber;
      SetLength(FState.Sections, SectionCount + 1);
      FState.Sections[SectionCount - 1] := Content.Sections[I];
      FState.Sections[SectionCount - 1].Number := N;
      FState.Sections[SectionCount - 1].Selected := True;
      FState.Sections[SectionCount - 1].Origin := Add3(Content.Sections[I].Origin, Way);
    end;
  Beside := FacesOfEdges(Content);
  Needed := nil;
  SetLength(Needed, Length(Content.Edges));
  { The outline of a face comes with it. }
  for I := 0 to High(Needed) do
  begin
    Needed[I] := not Content.Edges[I].Dead and (Content.Edges[I].Selected or not OnlySelected);
    for J := 0 to High(Beside[I]) do
      if Content.Faces[Beside[I][J]].Selected then Needed[I] := True;
  end;
  PutEdges(Content, Way, Needed);
  for I := 0 to High(FTouched) do
    FState.Edges[FTouched[I]].Selected := True;
  Change.Used := True;
  Change.Rule := crJoin;
  for I := 0 to High(Content.Faces) do
  begin
    if Content.Faces[I].Dead or (OnlySelected and not Content.Faces[I].Selected) then Continue;
    Change.Loops := nil;
    SetLength(Change.Loops, Length(Content.Faces[I].Loops));
    for J := 0 to High(Change.Loops) do
    begin
      SetLength(Change.Loops[J], Length(Content.Faces[I].Loops[J]));
      for K := 0 to High(Change.Loops[J]) do
        Change.Loops[J][K] := Add3(Content.Points[Content.Faces[I].Loops[J][K]], Way);
    end;
    Change.Normal := Content.Faces[I].Normal;
    Change.Paint := Content.Faces[I].Paint;
    InvertPlace(Moved, Back);
    Change.Paint.FrontMap := MovedMap(Change.Paint.FrontMap, Back);
    Change.Paint.BackMap := MovedMap(Change.Paint.BackMap, Back);
    N := FaceCount;
    ResolvePlane(Change.Loops[0][0], Change.Normal, nil, Change);
    { New faces come last. The one that has a corner of the copy inside is the copy. }
    for J := N to FaceCount - 1 do
      if not FState.Faces[J].Dead then
      begin
        K := 0;
        while (K < Length(FState.Faces[J].Loops[0])) and
          FState.Edges[EdgeBetween(FState.Faces[J].Loops[0][K], FState.Faces[J].Loops[0][
          (K + 1) mod Length(FState.Faces[J].Loops[0])])].Selected do
          Inc(K);
        if K < Length(FState.Faces[J].Loops[0]) then Continue;
        FState.Faces[J].Selected := True;
        FState.Faces[J].Hidden := Content.Faces[I].Hidden;
        FState.Faces[J].HiddenIn := Content.Faces[I].HiddenIn;
      end;
  end;
end;

procedure TSketchModel.CopySelected(const Way: TVector3);
var
  Old: TSketchState;
  I: Integer;
begin
  Old := CopyState(FState);
  SelectNone;
  for I := 0 to High(Old.Drawings) do
    if Old.Drawings[I].Selected then
    begin
      AddDrawing(Old.Drawings[I]);
      ChangePoint(FState.Drawings[DrawingCount - 1].Origin, pcMove, Way, Way, 0);
    end;
  Put(ContentOf(Old), Way, True);
end;

{ Guides and dimensions }

function TSketchModel.GuideCount: Integer;
begin
  Result := Length(FState.Guides);
end;

function TSketchModel.SizeCount: Integer;
begin
  Result := Length(FState.Sizes);
end;

function TSketchModel.GetGuide(Index: Integer): TSketchGuide;
begin
  Result := FState.Guides[Index];
end;

function TSketchModel.GetSize(Index: Integer): TSketchSize;
begin
  Result := FState.Sizes[Index];
end;

function TSketchModel.AddGuide(const Guide: TSketchGuide): Integer;
begin
  Result := GuideCount;
  SetLength(FState.Guides, Result + 1);
  FState.Guides[Result] := Guide;
end;

function TSketchModel.AddSize(const Size: TSketchSize): Integer;
begin
  Result := SizeCount;
  SetLength(FState.Sizes, Result + 1);
  FState.Sizes[Result] := Size;
end;

procedure TSketchModel.ChangeSize(Index: Integer; const Size: TSketchSize);
begin
  FState.Sizes[Index] := Size;
end;

procedure TSketchModel.EraseGuide(Index: Integer);
begin
  FState.Guides[Index].Dead := True;
end;

procedure TSketchModel.EraseSize(Index: Integer);
begin
  FState.Sizes[Index].Dead := True;
end;

procedure TSketchModel.EraseGuides;
begin
  FState.Guides := nil;
end;

procedure TSketchModel.SelectGuide(Index: Integer; Value: Boolean);
begin
  FState.Guides[Index].Selected := Value;
  Inc(FRevision);
end;

procedure TSketchModel.SelectSize(Index: Integer; Value: Boolean);
begin
  FState.Sizes[Index].Selected := Value;
  Inc(FRevision);
end;

{ The one that cuts of some planes, or -1 }
function CuttingOf(const Sections: TSketchSections; const Numbers: TArray<Integer>): Integer;
begin
  for Result := 0 to High(Sections) do
    if not Sections[Result].Dead and Has(Numbers, Sections[Result].Number) then Exit;
  Result := -1;
end;

function TSketchModel.ShownSections: TShownSections;
var
  Found: TShownSections;

  { Guides that end somewhere count for the size, too, as in SketchUp. }
  procedure AddGuides(const Content: TSketchContent; const World: TPlace3; var Box: TBox3);
  var
    I: Integer;
  begin
    for I := 0 to High(Content.Guides) do
      with Content.Guides[I] do
        if not Dead and not Endless then
        begin
          Box.Include(PlacePoint(World, A));
          Box.Include(PlacePoint(World, B));
        end;
    for I := 0 to High(Content.Places) do
      with Content.Places[I] do
        if IsShown(Content.Places[I]) and FNoted[Part] then
          AddGuides(FState.Parts[Part].Content, PlaceInside(World, Place), Box);
  end;

  procedure Look(const Content: TSketchContent; const World: TPlace3; Box: TBox3;
    Skip: Integer; IsMine: Boolean);
  var
    I, J, Cuts: Integer;
    One: TShownSection;
  begin
    if Content.Sections <> nil then AddGuides(Content, NoPlace3, Box);
    Cuts := CuttingOf(Content.Sections, FState.View.Cutting);
    for I := 0 to High(Content.Sections) do
    begin
      One.Section := Content.Sections[I];
      if One.Section.Dead or One.Section.Hidden or One.Section.Off then Continue;
      One.Frame := SectionFrame(One.Section, Box);
      for J := 0 to High(One.Frame) do
        One.Frame[J] := PlacePoint(World, One.Frame[J]);
      One.Section.Origin := PlacePoint(World, One.Section.Origin);
      One.Section.Normal := PlaceNormal(World, One.Section.Normal);
      One.Size := Length3(PlaceVector(World, Sub3(Box.Max, Box.Min)));
      if not Box.Filled then One.Size := Length3(Sub3(One.Frame[2], One.Frame[0]));
      One.Cuts := I = Cuts;
      One.Index := -1;
      if IsMine then One.Index := I;
      Found := Found + [One];
    end;
    for I := 0 to High(Content.Places) do
      with Content.Places[I] do
        if (I <> Skip) and IsShown(Content.Places[I]) and FNoted[Part] then
          Look(FState.Parts[Part].Content, PlaceInside(World, Place), PartBox(Part), -1, False);
  end;

var
  I: Integer;
  Around: TBox3;
begin
  Found := nil;
  Result := nil;
  if not FState.View.Style.Sections then Exit;
  if Pointer(FBoxParts) <> Pointer(FState.Parts) then FindBoxes;
  Around := Box;
  for I := 0 to OpenCount - 1 do
    with FState.Open[I] do
    begin
      Look(Outer, NoPlace3, Around, Index, False);
      Around := PlaceBox(Outer.Places[Index].Place, PartBox(Outer.Places[Index].Part));
    end;
  Look(ContentOf(FState), NoPlace3, Around, -1, True);
  Result := Found;
end;

function TSketchModel.ShownNotes: TShownNotes;
var
  Notes: TShownNotes;
  NumGuides, NumSizes: Integer;

  function ColorOf(Own, Outer: Integer; Usual: LongWord): LongWord;
  begin
    if not FState.View.Style.ByTag then Exit(Usual);
    if Own = 0 then Own := Outer;
    Result := TagColor(Own);
  end;

  { A dimension is never cut in two. It is only there when all that it measures is, and a
    label when its point is, wherever their lines go. }
  function IsCut(const Size: TSketchSize; const Cuts: TCutPlanes): Boolean;
  var
    I: Integer;
    P, Q: TVector3;
  begin
    P := Size.A;
    Q := Size.B;
    if Size.Kind = zkDiameter then SizeLine(Size, P, Q);
    Result := False;
    if (Size.Kind = zkLabel) and Size.Fixed then Exit;
    for I := 0 to High(Cuts) do
      Result := Result or (Min(CutSide(Cuts[I], P), CutSide(Cuts[I], Q)) < -2 * CutRoom);
  end;

  { Owner is -1 or -2, or 0 for what is worked on. What has no tag looks like Tag. }
  procedure Look(const Content: TSketchContent; const World: TPlace3; Tag, Owner,
    Skip: Integer; const Cuts: TCutPlanes);
  var
    I, Within: Integer;
    Ink: LongWord;
    Inner: TPlace3;
    Plane: TCutPlane;
    Mine: TCutPlanes;
  begin
    if FState.View.Style.Guides then
      for I := 0 to High(Content.Guides) do
      begin
        if Content.Guides[I].Dead or not IsSeen(Content.Guides[I].Hidden) or
          Content.Guides[I].Off then
          Continue;
        if NumGuides = Length(Notes.Guides) then
        begin
          SetLength(Notes.Guides, NumGuides * 2 + 8);
          SetLength(Notes.GuideOwners, NumGuides * 2 + 8);
          SetLength(Notes.GuideColors, NumGuides * 2 + 8);
          SetLength(Notes.GuideCuts, NumGuides * 2 + 8);
        end;
        Notes.Guides[NumGuides] := MovedGuide(Content.Guides[I], World);
        Notes.GuideOwners[NumGuides] := Owner;
        if Owner = 0 then Notes.GuideOwners[NumGuides] := I;
        Notes.GuideColors[NumGuides] := ColorOf(Content.Guides[I].Tag, Tag,
          FState.View.Style.GuideColor);
        Notes.GuideCuts[NumGuides] := Cuts;
        Inc(NumGuides);
      end;
    for I := 0 to High(Content.Sizes) do
    begin
      if Content.Sizes[I].Dead or not IsSeen(Content.Sizes[I].Hidden) or
        Content.Sizes[I].Off or IsCut(MovedSize(Content.Sizes[I], World), Cuts) then
        Continue;
      if NumSizes = Length(Notes.Sizes) then
      begin
        SetLength(Notes.Sizes, NumSizes * 2 + 8);
        SetLength(Notes.SizeOwners, NumSizes * 2 + 8);
        SetLength(Notes.SizeColors, NumSizes * 2 + 8);
      end;
      Notes.Sizes[NumSizes] := MovedSize(Content.Sizes[I], World);
      Notes.SizeOwners[NumSizes] := Owner;
      if Owner = 0 then Notes.SizeOwners[NumSizes] := I;
      Ink := SizeInk;
      if Content.Sizes[I].Paint > 0 then
        Ink := LongWord(FState.Materials[Content.Sizes[I].Paint - 1].Color);
      Notes.SizeColors[NumSizes] := ColorOf(Content.Sizes[I].Tag, Tag, Ink);
      Inc(NumSizes);
    end;
    for I := 0 to High(Content.Places) do
    begin
      if (I = Skip) or not IsShown(Content.Places[I]) or not FNoted[Content.Places[I].Part] then
        Continue;
      Inner := PlaceInside(World, Content.Places[I].Place);
      Within := Content.Places[I].Tag;
      if Within = 0 then Within := Tag;
      Mine := Cuts;
      if CutOf(FState.Parts[Content.Places[I].Part].Content, Plane) then
        Mine := Mine + [PlacedCut(Plane, Inner)];
      Look(FState.Parts[Content.Places[I].Part].Content, Inner, Within, Min(Owner, -1), -1, Mine);
    end;
  end;

var
  I: Integer;
begin
  if Pointer(FBoxParts) <> Pointer(FState.Parts) then FindBoxes;
  Notes := Default(TShownNotes);
  NumGuides := 0;
  NumSizes := 0;
  Notes.Units := FState.Units;
  Look(ContentOf(FState), NoPlace3, OpenTag(OpenCount), 0, -1, CutsAt(OpenCount));
  for I := 0 to OpenCount - 1 do
    Look(FState.Open[I].Outer, NoPlace3, OpenTag(I), -2, FState.Open[I].Index, CutsAt(I));
  SetLength(Notes.Guides, NumGuides);
  SetLength(Notes.GuideOwners, NumGuides);
  SetLength(Notes.GuideColors, NumGuides);
  SetLength(Notes.GuideCuts, NumGuides);
  SetLength(Notes.Sizes, NumSizes);
  SetLength(Notes.SizeOwners, NumSizes);
  SetLength(Notes.SizeColors, NumSizes);
  Result := Notes;
end;

{ The tag that things without one have inside of so many open parts }
function TSketchModel.OpenTag(Level: Integer): Integer;
var
  I, Tag: Integer;
begin
  Result := 0;
  for I := 0 to Level - 1 do
  begin
    Tag := FState.Open[I].Outer.Places[FState.Open[I].Index].Tag;
    if Tag > 0 then Result := Tag;
  end;
end;

{ How far along the line from A to B a point on it is, from 0 to 1. Less than 0 when it is
  not on the line. }
function PartOfLine(const P, A, B: TVector3): Double;
var
  Way: TVector3;
  Size, Part: Double;
begin
  Result := -1;
  Way := Sub3(B, A);
  Size := Dot3(Way, Way);
  if Size <= 0 then Exit;
  Part := Dot3(Sub3(P, A), Way) / Size;
  if (Part >= 0) and (Part <= 1) and
    (Length3(Sub3(P, Add3(A, Scale3(Way, Part)))) <= SamePoint) then
    Result := Part;
end;

procedure TSketchModel.MoveNotes(const Old: TSketchContent; const Change: TPlace3);

  { Whether a point belongs to an edge of a part }
  function IsIn(const P: TVector3; Part: Integer; const World: TPlace3): Boolean;
  var
    Box: TBox3;
    I: Integer;
  begin
    Result := False;
    if not PartBox(Part).Filled then Exit;
    Box := PlaceBox(World, PartBox(Part));
    if (P.X < Box.Min.X - SamePoint) or (P.X > Box.Max.X + SamePoint) or
      (P.Y < Box.Min.Y - SamePoint) or (P.Y > Box.Max.Y + SamePoint) or
      (P.Z < Box.Min.Z - SamePoint) or (P.Z > Box.Max.Z + SamePoint) then Exit;
    with FState.Parts[Part].Content do
    begin
      for I := 0 to High(Edges) do
        if PartOfLine(P, PlacePoint(World, Points[Edges[I].A]),
          PlacePoint(World, Points[Edges[I].B])) >= 0 then Exit(True);
      for I := 0 to High(Places) do
        if IsIn(P, Places[I].Part, PlaceInside(World, Places[I].Place)) then Exit(True);
    end;
  end;

  { Finds where a point has gone with what it was at }
  function Follow(var P: TVector3): Boolean;
  var
    I: Integer;
    Part: Double;
    Was: TVector3;
  begin
    Was := P;
    for I := 0 to High(Old.Edges) do
    begin
      if Old.Edges[I].Dead then Continue;
      Part := PartOfLine(P, Old.Points[Old.Edges[I].A], Old.Points[Old.Edges[I].B]);
      if Part < 0 then Continue;
      P := Add3(Scale3(FState.Points[Old.Edges[I].A], 1 - Part),
        Scale3(FState.Points[Old.Edges[I].B], Part));
      Exit(Length3(Sub3(P, Was)) > 1e-9);
    end;
    for I := 0 to High(Old.Places) do
      if Old.Places[I].Selected and not Old.Places[I].Dead and not Old.Places[I].Locked and
        IsIn(P, Old.Places[I].Part, Old.Places[I].Place) then
      begin
        P := PlacePoint(Change, P);
        Exit(True);
      end;
    Result := False;
  end;

  { One end can be what everything turns around. }
  function IsWith(const Was, P: TVector3): Boolean;
  begin
    Result := Length3(Sub3(PlacePoint(Change, Was), P)) <= SamePoint;
  end;

var
  I: Integer;
  Size: TSketchSize;
  AMoved, BMoved: Boolean;
  P, Q: TVector3;
begin
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected then
      FState.Guides[I] := MovedGuide(FState.Guides[I], Change);
  for I := 0 to SizeCount - 1 do
  begin
    Size := FState.Sizes[I];
    if Size.Dead or Size.Fixed then Continue;
    AMoved := Follow(Size.A);
    BMoved := Follow(Size.B);
    if Size.Kind <> zkLength then
    begin
      { The center is at no corner, and goes with the circle. }
      if BMoved then FState.Sizes[I] := MovedSize(FState.Sizes[I], Change);
    end
    else if (AMoved or BMoved) and IsWith(FState.Sizes[I].A, Size.A) and
      IsWith(FState.Sizes[I].B, Size.B) then
    begin
      Size.Way := PlaceVector(Change, Size.Way);
      if Length3(Size.Axis) > 0.5 then
        Size.Axis := Normalize3(PlaceVector(Change, Size.Axis));
      StraightenSize(Size);
      FState.Sizes[I] := Size;
    end
    else if AMoved or BMoved then
    begin
      StraightenSize(Size);
      FState.Sizes[I] := Size;
    end;
    if AMoved or BMoved or not FState.Sizes[I].Selected then Continue;
    { Only the line goes away, and what it measures stays. }
    Size := FState.Sizes[I];
    SizeLine(Size, P, Q);
    if Size.Kind <> zkLength then
    begin
      P := Add3(Size.B, Size.Way);
      Size.Way := Sub3(PlacePoint(Change, P), Size.B);
    end
    else
    begin
      Q := Sub3(PlacePoint(Change, P), Size.A);
      Size.Way := Sub3(Q, Scale3(SizeWay(Size), Dot3(Q, SizeWay(Size))));
    end;
    FState.Sizes[I] := Size;
  end;
end;

function CircleThrough(const A, B, C: TVector3; out Center, Normal: TVector3): Boolean;
var
  U, V, W: TVector3;
  D: Double;
begin
  U := Sub3(B, A);
  V := Sub3(C, A);
  W := Cross3(U, V);
  D := 2 * Dot3(W, W);
  Result := D >= 1e-12;
  if not Result then Exit;
  Normal := Normalize3(W);
  Center := Add3(A, Scale3(Add3(Scale3(Cross3(W, U), Dot3(V, V)),
    Scale3(Cross3(V, W), Dot3(U, U))), 1 / D));
end;

function TSketchModel.FindRound(Edge: Integer; out Round: TSketchRound): Boolean;
var
  Curve, I, First, Last, N: Integer;
begin
  Result := False;
  Round := Default(TSketchRound);
  Curve := FState.Edges[Edge].Curve;
  if Curve <= 0 then Exit;
  First := Edge;
  while (First > 0) and (FState.Edges[First - 1].Curve = Curve) do Dec(First);
  Last := Edge;
  while (Last < EdgeCount - 1) and (FState.Edges[Last + 1].Curve = Curve) do Inc(Last);
  if Last - First < 2 then Exit;
  { The edges come one after the other, but each one can go either way. }
  N := 0;
  SetLength(Round.Corners, (Last - First + 1) * 2);
  for I := First to Last do
  begin
    Round.Corners[N] := FState.Points[FState.Edges[I].A];
    Round.Corners[N + 1] := FState.Points[FState.Edges[I].B];
    Inc(N, 2);
  end;
  if not CircleThrough(Round.Corners[0], Round.Corners[N div 3], Round.Corners[N * 2 div 3],
    Round.Center, Round.Normal) then Exit;
  Round.Radius := Length3(Sub3(Round.Corners[0], Round.Center));
  for I := 0 to High(Round.Corners) do
    if (Abs(Length3(Sub3(Round.Corners[I], Round.Center)) - Round.Radius) >
      Round.Radius * 1e-3) or (Abs(Dot3(Sub3(Round.Corners[I], Round.Center),
      Round.Normal)) > Round.Radius * 1e-3) then Exit;
  { In a closed one every corner is there twice. }
  Round.Whole := True;
  for I := 0 to High(Round.Corners) do
  begin
    N := 0;
    for First := 0 to High(Round.Corners) do
      if Length3(Sub3(Round.Corners[I], Round.Corners[First])) <= SamePoint then Inc(N);
    if N < 2 then Round.Whole := False;
  end;
  Result := True;
end;

procedure TSketchModel.Resize(Factor: Double);
var
  { In faces with a paint Back is the material behind. }
  Change, Home: TPlace3;
  I: Integer;
begin
  Change := ChangedPlace(pcScale, Vector3(0, 0, 0), Vector3(Factor, Factor, Factor), 0);
  if not InvertPlace(Change, Home) then Exit;
  for I := 0 to PointCount - 1 do
    FState.Points[I] := Scale3(FState.Points[I], Factor);
  for I := 0 to PlaceCount - 1 do
    FState.Places[I].Place := PlaceInside(Change, FState.Places[I].Place);
  for I := 0 to FaceCount - 1 do
    with FState.Faces[I].Paint do
    begin
      FrontMap := MovedMap(FrontMap, Home);
      BackMap := MovedMap(BackMap, Home);
    end;
  for I := 0 to GuideCount - 1 do
    FState.Guides[I] := MovedGuide(FState.Guides[I], Change);
  for I := 0 to SizeCount - 1 do
    FState.Sizes[I] := MovedSize(FState.Sizes[I], Change);
  if OpenCount > 0 then Exit;
  MoveSections(Change, False);
  for I := 0 to DrawingCount - 1 do
    ScaleDrawing(I, Vector3(0, 0, 0), Factor);
end;

{ Section planes }

function TSketchModel.SectionCount: Integer;
begin
  Result := Length(FState.Sections);
end;

function TSketchModel.GetSection(Index: Integer): TSketchSection;
begin
  Result := FState.Sections[Index];
end;

function TSketchModel.AddSection(const Section: TSketchSection): Integer;
begin
  Result := SectionCount;
  SetLength(FState.Sections, Result + 1);
  FState.Sections[Result] := Section;
  FState.Sections[Result].Number := NewSectionNumber;
  UseSection(FState.Sections[Result].Number);
end;

procedure TSketchModel.ChangeSection(Index: Integer; const Section: TSketchSection);
var
  Number: Integer;
begin
  Number := FState.Sections[Index].Number;
  FState.Sections[Index] := Section;
  FState.Sections[Index].Number := Number;
end;

procedure TSketchModel.EraseSection(Index: Integer);
begin
  FState.Sections[Index].Dead := True;
end;

procedure TSketchModel.SelectSection(Index: Integer; Value: Boolean);
begin
  FState.Sections[Index].Selected := Value;
  Inc(FRevision);
end;

function TSketchModel.NewSectionNumber: Integer;
begin
  Inc(FState.LastSection);
  Result := FState.LastSection;
end;

function TSketchModel.ActiveSection: Integer;
begin
  Result := CuttingOf(FState.Sections, FState.View.Cutting);
end;

function TSketchModel.NextSection: Integer;
begin
  Result := FState.LastSection + 1;
end;

{ Those in other contents go on cutting. }
procedure TSketchModel.UseSection(Number: Integer);
var
  Rest: TArray<Integer>;
  I, J: Integer;
  Here: Boolean;
begin
  Rest := nil;
  for I := 0 to High(FState.View.Cutting) do
  begin
    Here := False;
    for J := 0 to SectionCount - 1 do
      if FState.Sections[J].Number = FState.View.Cutting[I] then Here := True;
    if not Here then Rest := Rest + [FState.View.Cutting[I]];
  end;
  if Number > 0 then Rest := Rest + [Number];
  FState.View.Cutting := Rest;
end;

procedure TSketchModel.ActivateSection(Index: Integer);
begin
  if Index = ActiveSection then Exit;
  if Index >= 0 then
    UseSection(FState.Sections[Index].Number)
  else
    UseSection(0);
  ViewChanged;
  Inc(FRevision);
end;

function TSketchModel.CutOf(const Content: TSketchContent; out Plane: TCutPlane): Boolean;
var
  Index: Integer;
begin
  Index := -1;
  if FState.View.Style.Cuts and (Content.Sections <> nil) then
    Index := CuttingOf(Content.Sections, FState.View.Cutting);
  Result := Index >= 0;
  if Result then
    Plane := SectionPlane(Content.Sections[Index])
  else
    Plane := Default(TCutPlane);
end;

function TSketchModel.FindCut(out Plane: TCutPlane): Boolean;
begin
  Result := CutOf(ContentOf(FState), Plane);
end;

function TSketchModel.CutsAt(Level: Integer): TCutPlanes;
var
  I: Integer;
  Plane: TCutPlane;
  Found: Boolean;
begin
  Result := nil;
  if not FState.View.Style.Cuts or (FState.View.Cutting = nil) then Exit;
  for I := 0 to Level do
  begin
    if I < OpenCount then
      Found := CutOf(FState.Open[I].Outer, Plane)
    else
      Found := FindCut(Plane);
    if Found then Result := Result + [Plane];
  end;
end;

function TSketchModel.IsCutAway(const P: TVector3): Boolean;
var
  Planes: TCutPlanes;
  I: Integer;
begin
  { What lies in the plane itself can still be used. }
  Planes := CutsAt(OpenCount);
  for I := 0 to High(Planes) do
    if CutSide(Planes[I], P) < -CutRoom - SamePlane then Exit(True);
  Result := False;
end;

function TSketchModel.IsCutAway(const Box: TBox3): Boolean;
var
  Planes: TCutPlanes;
  P: TVector3;
  I: Integer;
begin
  Result := False;
  if not Box.Filled then Exit;
  Planes := CutsAt(OpenCount);
  for I := 0 to High(Planes) do
  begin
    { The corner that is the farthest one on the side that stays }
    P := Box.Min;
    if Planes[I].Normal.X > 0 then P.X := Box.Max.X;
    if Planes[I].Normal.Y > 0 then P.Y := Box.Max.Y;
    if Planes[I].Normal.Z > 0 then P.Z := Box.Max.Z;
    if CutSide(Planes[I], P) < 0 then Exit(True);
  end;
end;

function TSketchModel.CutRay(const Ray: TRay3; Level: Integer; out Start,
  Stop: Double): Boolean;
var
  Planes: TCutPlanes;
  I: Integer;
begin
  Start := 0;
  Stop := MaxDouble;
  Planes := CutsAt(Level);
  for I := 0 to High(Planes) do
    if not CutWay(Planes[I], Ray, Start, Stop) then Exit(False);
  Result := True;
end;

procedure TSketchModel.MoveSections(const Change: TPlace3; OnlySelected: Boolean);
var
  I: Integer;
begin
  for I := 0 to SectionCount - 1 do
    with FState.Sections[I] do
    begin
      if OnlySelected and not Selected then Continue;
      Origin := PlacePoint(Change, Origin);
      Normal := Normalize3(PlaceNormal(Change, Normal));
    end;
end;

{ Parts }

procedure TSketchModel.MovePlaces(const Change: TPlace3; const Rigid: TArray<Boolean>);
var
  I, J, K: Integer;
  Back: TPlace3;
  Whole: Boolean;
begin
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Locked then
      FState.Places[I].Place := PlaceInside(Change, FState.Places[I].Place);
  { The pictures on faces of which all corners move go with them. }
  if not InvertPlace(Change, Back) then Exit;
  for I := 0 to FaceCount - 1 do
    with FState.Faces[I] do
    begin
      if Dead or ((Paint.FrontMap = nil) and (Paint.BackMap = nil)) then Continue;
      Whole := True;
      for J := 0 to High(Loops) do
        for K := 0 to High(Loops[J]) do
          Whole := Whole and Rigid[Loops[J][K]];
      if not Whole then Continue;
      Paint.FrontMap := MovedMap(Paint.FrontMap, Back);
      Paint.BackMap := MovedMap(Paint.BackMap, Back);
    end;
end;

procedure TSketchModel.FindBoxes;
var
  Done: TMarks;

  procedure Find(Part: Integer);
  var
    I: Integer;
  begin
    if Done[Part] then Exit;
    Done[Part] := True;
    FBoxes[Part] := FState.Parts[Part].Box;
    FNoted[Part] := (FState.Parts[Part].Content.Guides <> nil) or
      (FState.Parts[Part].Content.Sizes <> nil) or
      (FState.Parts[Part].Content.Sections <> nil);
    with FState.Parts[Part].Content do
      for I := 0 to High(Places) do
      begin
        if not IsShown(Places[I]) then Continue;
        Find(Places[I].Part);
        IncludeBox(FBoxes[Part], PlaceBox(Places[I].Place, FBoxes[Places[I].Part]));
        FNoted[Part] := FNoted[Part] or FNoted[Places[I].Part];
      end;
  end;

var
  I: Integer;
begin
  Done := nil;
  SetLength(Done, PartCount);
  SetLength(FBoxes, PartCount);
  SetLength(FNoted, PartCount);
  for I := 0 to PartCount - 1 do
    Find(I);
  FBoxParts := FState.Parts;
end;

function TSketchModel.PartBox(Part: Integer): TBox3;
begin
  if Pointer(FBoxParts) <> Pointer(FState.Parts) then FindBoxes;
  Result := FBoxes[Part];
end;

function TSketchModel.PlacedBox(Index: Integer): TBox3;
begin
  Result := PlaceBox(FState.Places[Index].Place, PartBox(FState.Places[Index].Part));
end;

function RayMeetsBox(const Ray: TRay3; const Box: TBox3): Boolean;
var
  First, Last: Double;

  procedure Clip(Origin, Way, Low, High: Double);
  var
    A, B: Double;
  begin
    if Abs(Way) < 1e-300 then
    begin
      if (Origin < Low - SamePoint) or (Origin > High + SamePoint) then Last := -1;
      Exit;
    end;
    A := (Low - SamePoint - Origin) / Way;
    B := (High + SamePoint - Origin) / Way;
    First := Max(First, Min(A, B));
    Last := Min(Last, Max(A, B));
  end;

begin
  if not Box.Filled then Exit(False);
  First := 0;
  Last := MaxDouble;
  Clip(Ray.Origin.X, Ray.Direction.X, Box.Min.X, Box.Max.X);
  Clip(Ray.Origin.Y, Ray.Direction.Y, Box.Min.Y, Box.Max.Y);
  Clip(Ray.Origin.Z, Ray.Direction.Z, Box.Min.Z, Box.Max.Z);
  Result := First <= Last;
end;

function TSketchModel.TurnedPlace(const Place: TSketchPlace; const Ray: TRay3): TPlace3;
var
  Up, Way: TVector3;
begin
  Result := Place.Place;
  if not FState.Parts[Place.Part].Turns or (Length3(Result.Z) < 1e-9) then Exit;
  { It turns around its own Z axis, and is as wide, deep and high as before. After it was
    stretched in another direction, only turning it inside of its place would leave it askew. }
  Up := Normalize3(Result.Z);
  Way := Sub3(Ray.Ahead, Scale3(Up, Dot3(Ray.Ahead, Up)));
  if Length3(Way) < 1e-6 * Length3(Ray.Ahead) then Exit;
  { The front of a part is at -Y. }
  Way := Normalize3(Way);
  Result.Y := Scale3(Way, Length3(Place.Place.Y));
  Result.X := Scale3(Cross3(Way, Up), Length3(Place.Place.X));
  if Dot3(Cross3(Place.Place.X, Place.Place.Y), Up) < 0 then Result.X := Scale3(Result.X, -1);
end;

function TSketchModel.TurnedToSun(const Place: TSketchPlace; const Ray: TRay3): TPlace3;
var
  Turn: TPlace3;
  X, Y, Angle: Double;
begin
  Result := Place.Place;
  if not FState.Parts[Place.Part].Turns or (Length3(Result.X) < 1e-9) or
    (Length3(Result.Y) < 1e-9) then Exit;
  { SketchUp turns it inside of its place, by the angle without what is stretched. Another
    side of it can be the stretched one then. }
  X := -Dot3(Ray.Ahead, Normalize3(Result.X));
  Y := -Dot3(Ray.Ahead, Normalize3(Result.Y));
  if Sqr(X) + Sqr(Y) < 1e-12 then Exit;
  Angle := ArcTan2(Y, X) + Pi / 2;
  Turn := NoPlace3;
  Turn.X := Vector3(Cos(Angle), Sin(Angle), 0);
  Turn.Y := Vector3(-Sin(Angle), Cos(Angle), 0);
  Result := PlaceInside(Place.Place, Turn);
end;

{ The nearest one of some places, or -1 }
function NearestPlace(Model: TSketchModel; const Places: TSketchPlaces; Skip: Integer;
  const Ray: TRay3; Start, Stop: Double; out Distance: Double; out Normal: TVector3): Integer;
var
  I, Face: Integer;
  First, Last: Double;
  Plane: TCutPlane;
  Inner: TRay3;
  Way: Double;
  Side: TVector3;
  Content: TSketchContent;
  Place: TPlace3;
begin
  Result := -1;
  Distance := MaxDouble;
  Normal := Vector3(0, 0, 1);
  for I := 0 to High(Places) do
  begin
    if not Model.IsShown(Places[I]) or (I = Skip) then Continue;
    Place := Model.TurnedPlace(Places[I], Ray);
    if not RayInside(Ray, Place, Inner) or
      not RayMeetsBox(Inner, Model.PartBox(Places[I].Part)) then Continue;
    Content := Model.FState.Parts[Places[I].Part].Content;
    First := Start;
    Last := Stop;
    if Model.CutOf(Content, Plane) and not CutWay(Plane, Inner, First, Last) then Continue;
    Face := ContentFaceAt(Content, Inner, Way, First, Model.IsSeen(True));
    if (Face >= 0) and (Way <= Last) and (Way < Distance) then
    begin
      Distance := Way;
      Normal := PlaceNormal(Place, Content.Faces[Face].Normal);
      Result := I;
    end;
    if (Content.Places <> nil) and
      (NearestPlace(Model, Content.Places, -1, Inner, First, Last, Way, Side) >= 0) and
      (Way < Distance) then
    begin
      Distance := Way;
      Normal := PlaceNormal(Place, Side);
      Result := I;
    end;
  end;
end;

function TSketchModel.PlaceAt(const Ray: TRay3; out Distance: Double): Integer;
var
  Normal: TVector3;
begin
  Result := PlaceAt(Ray, Distance, Normal);
end;

function TSketchModel.PlaceAt(const Ray: TRay3; out Distance: Double;
  out Normal: TVector3): Integer;
var
  Start, Stop: Double;
begin
  Distance := MaxDouble;
  Normal := Vector3(0, 0, 1);
  if not CutRay(Ray, OpenCount, Start, Stop) then Exit(-1);
  Result := NearestPlace(Self, FState.Places, -1, Ray, Start, Stop, Distance, Normal);
end;

function TSketchModel.Meets(const Ray: TRay3; out Distance: Double): Boolean;
var
  Normal: TVector3;
begin
  Result := Meets(Ray, Distance, Normal);
end;

function TSketchModel.Meets(const Ray: TRay3; out Distance: Double;
  out Normal: TVector3): Boolean;
var
  I, Found: Integer;
  Way, Start, Stop: Double;
  Side: TVector3;

  procedure Offer(const Normal: TVector3);
  begin
    if (Found < 0) or (Way >= Distance) or (Way > Stop) then Exit;
    Distance := Way;
    Side := Normal;
  end;

var
  Next: TVector3;
begin
  Distance := MaxDouble;
  Side := Vector3(0, 0, 1);
  Normal := Side;
  if CutRay(Ray, OpenCount, Start, Stop) then
  begin
    Found := FaceAt(Ray, Way);
    if Found >= 0 then Offer(FState.Faces[Found].Normal);
    Found := NearestPlace(Self, FState.Places, -1, Ray, Start, Stop, Way, Next);
    Offer(Next);
  end;
  for I := 0 to OpenCount - 1 do
    with FState.Open[I] do
    begin
      if not CutRay(Ray, I, Start, Stop) then Continue;
      Found := ContentFaceAt(Outer, Ray, Way, Start, IsSeen(True));
      if Found >= 0 then Offer(Outer.Faces[Found].Normal);
      Found := NearestPlace(Self, Outer.Places, Index, Ray, Start, Stop, Way, Next);
      Offer(Next);
    end;
  Normal := Side;
  Result := Distance < MaxDouble;
end;

{ How often a part is placed in the model }
function TSketchModel.CountPlaces(Part: Integer): Integer;
var
  Done: TMarks;
  Count: Integer;

  procedure Look(const Places: TSketchPlaces);
  var
    I: Integer;
  begin
    for I := 0 to High(Places) do
    begin
      if Places[I].Dead then Continue;
      if Places[I].Part = Part then Inc(Count);
      if Done[Places[I].Part] then Continue;
      Done[Places[I].Part] := True;
      Look(FState.Parts[Places[I].Part].Content.Places);
    end;
  end;

begin
  Done := nil;
  SetLength(Done, PartCount);
  Count := 0;
  if OpenCount > 0 then
    Look(FState.Open[0].Outer.Places)
  else
    Look(FState.Places);
  Result := Count;
end;

{ Puts what was changed in the open part into the list of parts, so that it is changed at its
  other places, too. A group gets a part of its own for that. }
procedure TSketchModel.StoreParts;
var
  Level, Part, Around: Integer;
  Content: TSketchContent;
  Back: TPlace3;
  Again: TMarks;
begin
  { The groups inside of a group that gets a part of its own need one, too. }
  Again := nil;
  Around := -1;
  SetLength(Again, OpenCount);
  for Level := 0 to OpenCount - 1 do
  begin
    Part := FState.Open[Level].Outer.Places[FState.Open[Level].Index].Part;
    Again[Level] := FState.Parts[Part].IsGroup and
      ((Level > 0) and Again[Level - 1] or (CountPlaces(Part) > 1)) and
      not ((Level > 0) and (FState.Parts[Around].Copies <> ''));
    Around := Part;
  end;
  Content := ContentOf(FState);
  for Level := OpenCount - 1 downto 0 do
  begin
    Part := FState.Open[Level].Outer.Places[FState.Open[Level].Index].Part;
    if Again[Level] then
    begin
      SetLength(FState.Parts, PartCount + 1);
      FState.Parts[PartCount - 1] := FState.Parts[Part];
      Part := PartCount - 1;
      FState.Open[Level].Outer.Places := System.Copy(FState.Open[Level].Outer.Places);
      FState.Open[Level].Outer.Places[FState.Open[Level].Index].Part := Part;
    end;
    InvertPlace(FState.Open[Level].World, Back);
    FState.Parts[Part].Content := MovedContent(Content, Back);
    FState.Parts[Part].Box := ContentBox(FState.Parts[Part].Content);
    { They are not as they were made any more. }
    if Level = OpenCount - 1 then
    begin
      FState.Parts[Part].Letters := '';
      FState.Parts[Part].Copies := '';
    end;
    Inc(FLastChange);
    FState.Parts[Part].Version := FLastChange;
    FBoxParts := nil;
    { The part around it has the new part at this place now. }
    if not Again[Level] then Break;
    Content := FState.Open[Level].Outer;
  end;
end;

function TSketchModel.OpenPart(Index: Integer): Boolean;
var
  Content: TSketchContent;
  Back: TPlace3;
  I: Integer;
begin
  if FChanging then
    raise ESketchError.Create('The model is being changed.');
  Result := InvertPlace(FState.Places[Index].Place, Back);
  if not Result then Exit;
  SelectNone;
  SetLength(FState.Open, OpenCount + 1);
  FState.Open[OpenCount - 1].Outer := ContentOf(FState);
  FState.Open[OpenCount - 1].Index := Index;
  FState.Open[OpenCount - 1].World := FState.Places[Index].Place;
  Content := FState.Parts[FState.Places[Index].Part].Content;
  Content.Faces := System.Copy(Content.Faces);
  { The pictures begin at the origin of the part, which is somewhere else in the world. }
  for I := 0 to High(Content.Faces) do
    with Content.Faces[I] do
    begin
      if (Paint.Front > 0) and (Paint.FrontMap = nil) and
        (FState.Materials[Paint.Front - 1].Image <> nil) then
        Paint.FrontMap := PlainMap(Normal, FState.Materials[Paint.Front - 1]);
      if (Paint.Back > 0) and (Paint.BackMap = nil) and
        (FState.Materials[Paint.Back - 1].Image <> nil) then
        Paint.BackMap := PlainMap(Normal, FState.Materials[Paint.Back - 1]);
    end;
  Content := MovedContent(Content, FState.Places[Index].Place);
  FState.Points := Content.Points;
  FState.Edges := Content.Edges;
  FState.Faces := Content.Faces;
  FState.Places := Content.Places;
  FState.Guides := Content.Guides;
  FState.Sizes := Content.Sizes;
  FState.Sections := Content.Sections;
  for I := 0 to EdgeCount - 1 do
    FState.LastCurve := Max(FState.LastCurve, FState.Edges[I].Curve);
  Inc(FRevision);
end;

procedure TSketchModel.ClosePart;
var
  Last: TOpenPart;
begin
  if FChanging then
    raise ESketchError.Create('The model is being changed.');
  if OpenCount = 0 then Exit;
  Last := FState.Open[OpenCount - 1];
  SetLength(FState.Open, OpenCount - 1);
  FState.Points := System.Copy(Last.Outer.Points);
  FState.Edges := System.Copy(Last.Outer.Edges);
  FState.Faces := System.Copy(Last.Outer.Faces);
  FState.Places := System.Copy(Last.Outer.Places);
  FState.Guides := System.Copy(Last.Outer.Guides);
  FState.Sizes := System.Copy(Last.Outer.Sizes);
  FState.Sections := System.Copy(Last.Outer.Sections);
  SelectNone;
  SelectPlace(Last.Index, IsShown(FState.Places[Last.Index]));
end;

function TSketchModel.Whole: TSketchState;
begin
  Result := CopyState(FState);
  if Result.Open = nil then Exit;
  Result.Points := Result.Open[0].Outer.Points;
  Result.Edges := Result.Open[0].Outer.Edges;
  Result.Faces := Result.Open[0].Outer.Faces;
  Result.Places := Result.Open[0].Outer.Places;
  Result.Guides := Result.Open[0].Outer.Guides;
  Result.Sizes := Result.Open[0].Outer.Sizes;
  Result.Sections := Result.Open[0].Outer.Sections;
  Result.Open := nil;
end;

{ A new part, and a place for it at the end. Low is where its own origin will be. }
procedure TSketchModel.AddPart(IsGroup: Boolean; const Name: string;
  const Content: TSketchContent; const Lay: TPlace3);
var
  Back: TPlace3;
begin
  InvertPlace(Lay, Back);
  SetLength(FState.Parts, PartCount + 1);
  FState.Parts[PartCount - 1] := Default(TSketchPart);
  FState.Parts[PartCount - 1].Name := Name;
  FState.Parts[PartCount - 1].IsGroup := IsGroup;
  FState.Parts[PartCount - 1].Content := MovedContent(Content, Back);
  FState.Parts[PartCount - 1].Box := ContentBox(FState.Parts[PartCount - 1].Content);
  Inc(FLastChange);
  FState.Parts[PartCount - 1].Version := FLastChange;
  FBoxParts := nil;
  SetLength(FState.Places, PlaceCount + 1);
  FState.Places[PlaceCount - 1] := Default(TSketchPlace);
  FState.Places[PlaceCount - 1].Part := PartCount - 1;
  FState.Places[PlaceCount - 1].Place := Lay;
  FState.Places[PlaceCount - 1].Selected := True;
end;

procedure TSketchModel.MakePart(IsGroup: Boolean; const Name: string);
var
  Beside: TIndexLists;
  Content: TSketchContent;
  Places: TIndexes;
  Lay, Back: TPlace3;
  I, J, K, N: Integer;
  Mine, Others: Boolean;

  function PlaceOf(Point: Integer): Integer;
  begin
    if Places[Point] < 0 then
    begin
      Places[Point] := Length(Content.Points);
      SetLength(Content.Points, Length(Content.Points) + 1);
      Content.Points[High(Content.Points)] := FState.Points[Point];
    end;
    Result := Places[Point];
  end;

begin
  Lay := Axes;
  Lay.Origin := SelectionBox.Min;
  Content := Default(TSketchContent);
  Places := nil;
  SetLength(Places, PointCount);
  for I := 0 to High(Places) do
    Places[I] := -1;
  Beside := AllFacesAt;
  for I := 0 to EdgeCount - 1 do
  begin
    if FState.Edges[I].Dead then Continue;
    Mine := FState.Edges[I].Selected;
    Others := False;
    for J := 0 to High(Beside[I]) do
      if FState.Faces[Beside[I][J]].Selected then
        Mine := True
      else
        Others := True;
    if not Mine then Continue;
    N := Length(Content.Edges);
    SetLength(Content.Edges, N + 1);
    Content.Edges[N] := FState.Edges[I];
    Content.Edges[N].A := PlaceOf(FState.Edges[I].A);
    Content.Edges[N].B := PlaceOf(FState.Edges[I].B);
    { A face that stays needs its edges. }
    if not Others then
      FState.Edges[I].Dead := True;
  end;
  for I := 0 to FaceCount - 1 do
  begin
    if FState.Faces[I].Dead or not FState.Faces[I].Selected then Continue;
    N := Length(Content.Faces);
    SetLength(Content.Faces, N + 1);
    Content.Faces[N] := FState.Faces[I];
    Content.Faces[N].Loops := nil;
    SetLength(Content.Faces[N].Loops, Length(FState.Faces[I].Loops));
    for J := 0 to High(FState.Faces[I].Loops) do
    begin
      SetLength(Content.Faces[N].Loops[J], Length(FState.Faces[I].Loops[J]));
      for K := 0 to High(FState.Faces[I].Loops[J]) do
        Content.Faces[N].Loops[J][K] := Places[FState.Faces[I].Loops[J][K]];
    end;
    FState.Faces[I].Dead := True;
  end;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Dead then
    begin
      SetLength(Content.Places, Length(Content.Places) + 1);
      Content.Places[High(Content.Places)] := FState.Places[I];
      FState.Places[I].Dead := True;
    end;
  if (Content.Edges = nil) and (Content.Places = nil) then Exit;
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected and not FState.Guides[I].Dead then
    begin
      SetLength(Content.Guides, Length(Content.Guides) + 1);
      Content.Guides[High(Content.Guides)] := FState.Guides[I];
      EraseGuide(I);
    end;
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected and not FState.Sizes[I].Dead then
    begin
      SetLength(Content.Sizes, Length(Content.Sizes) + 1);
      Content.Sizes[High(Content.Sizes)] := FState.Sizes[I];
      EraseSize(I);
    end;
  { One that cuts goes on, but only cuts what is in the part now. }
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected and not FState.Sections[I].Dead then
    begin
      Content.Sections := Content.Sections + [FState.Sections[I]];
      EraseSection(I);
    end;
  SelectNone;
  if (Lay.X.X < 1) or (Lay.Y.Y < 1) then
  begin
    { The corner is that of a box along the axes. }
    Lay.Origin := Vector3(0, 0, 0);
    InvertPlace(Lay, Back);
    Lay.Origin := PlacePoint(Lay, ContentBox(MovedContent(Content, Back)).Min);
  end;
  AddPart(IsGroup, Name, Content, Lay);
end;

function TSketchModel.WithOwnCurves(const Content: TSketchContent): TSketchContent;
var
  I, Last: Integer;
begin
  Result := Content;
  Result.Edges := System.Copy(Content.Edges);
  Last := 0;
  for I := 0 to High(Result.Edges) do
    if Result.Edges[I].Curve <> 0 then
    begin
      Last := Max(Last, Result.Edges[I].Curve);
      Inc(Result.Edges[I].Curve, FState.LastCurve);
    end;
  Inc(FState.LastCurve, Last);
end;

function TSketchModel.AddPlaced(IsGroup: Boolean; const Name: string;
  const Content: TSketchContent; const Place: TPlace3; const Letters, Copies: string): Integer;
begin
  AddPart(IsGroup, Name, WithOwnCurves(Content), NoPlace3);
  FState.Parts[PartCount - 1].Letters := Letters;
  FState.Parts[PartCount - 1].Copies := Copies;
  Result := PlaceCount - 1;
  FState.Places[Result].Place := Place;
end;

procedure TSketchModel.MakeOwn(Place: Integer);
begin
  if CountPlaces(FState.Places[Place].Part) < 2 then Exit;
  SetLength(FState.Parts, PartCount + 1);
  FState.Parts[PartCount - 1] := FState.Parts[FState.Places[Place].Part];
  FState.Places[Place].Part := PartCount - 1;
  FBoxParts := nil;
end;

procedure TSketchModel.RemakePart(Place: Integer; const Content: TSketchContent;
  const Letters, Copies: string);
var
  Part: Integer;
begin
  { The copies of a group stay as they are. }
  if FState.Parts[FState.Places[Place].Part].IsGroup then MakeOwn(Place);
  Part := FState.Places[Place].Part;
  FState.Parts[Part].Content := WithOwnCurves(Content);
  FState.Parts[Part].Box := ContentBox(FState.Parts[Part].Content);
  FState.Parts[Part].Letters := Letters;
  FState.Parts[Part].Copies := Copies;
  Inc(FLastChange);
  FState.Parts[Part].Version := FLastChange;
  FBoxParts := nil;
end;

function TSketchModel.AddGroup(const Name: string; const Content: TSketchContent): Integer;
var
  Back, Place: TPlace3;
  Moved: TSketchContent;
begin
  Place := NoPlace3;
  Place.Origin := ContentBox(Content).Min;
  Back := NoPlace3;
  Back.Origin := Scale3(Place.Origin, -1);
  Moved := MovedContent(Content, Back);
  { It can come from where the tags were not known. }
  ChangeContent(Moved, Default(TContentChange));
  Result := AddPlaced(True, Name, Moved, Place);
end;

function TSketchModel.AddModel(const Name: string; const Source: TSketchState): Integer;
var
  Change: TContentChange;
  Content: TSketchContent;
  I, J, First, Last: Integer;

  { The numbers of the parts and curves, too }
  procedure Take(var Content: TSketchContent);
  var
    I: Integer;
  begin
    ChangeContent(Content, Change);
    Content.Places := System.Copy(Content.Places);
    for I := 0 to High(Content.Places) do
    begin
      Inc(Content.Places[I].Part, First);
      Content.Places[I].Selected := False;
      { These are the scenes of the other model. }
      Content.Places[I].HiddenIn := nil;
    end;
    Content.Guides := System.Copy(Content.Guides);
    for I := 0 to High(Content.Guides) do
      Content.Guides[I].HiddenIn := nil;
    Content.Sizes := System.Copy(Content.Sizes);
    for I := 0 to High(Content.Sizes) do
      Content.Sizes[I].HiddenIn := nil;
    Content.Sections := System.Copy(Content.Sections);
    for I := 0 to High(Content.Sections) do
    begin
      Content.Sections[I].HiddenIn := nil;
      Content.Sections[I].Number := NewSectionNumber;
    end;
    Content.Edges := System.Copy(Content.Edges);
    for I := 0 to High(Content.Edges) do
    begin
      Content.Edges[I].Selected := False;
      Content.Edges[I].HiddenIn := nil;
      if Content.Edges[I].Curve = 0 then Continue;
      Last := Max(Last, Content.Edges[I].Curve);
      Inc(Content.Edges[I].Curve, FState.LastCurve);
    end;
    Content.Faces := System.Copy(Content.Faces);
    for I := 0 to High(Content.Faces) do
    begin
      Content.Faces[I].Selected := False;
      Content.Faces[I].HiddenIn := nil;
    end;
  end;

begin
  Change := Default(TContentChange);
  SetLength(Change.Materials, Length(Source.Materials) + 1);
  for I := 1 to High(Change.Materials) do
  begin
    Change.Materials[I] := FindSame(Source.Materials[I - 1]);
    if Change.Materials[I] = 0 then
      Change.Materials[I] := AddMaterial(Source.Materials[I - 1]);
  end;
  SetLength(Change.Tags, Length(Source.Tags) + 1);
  for I := 1 to High(Change.Tags) do
  begin
    for J := 1 to TagCount do
      if FState.Tags[J - 1].Name = Source.Tags[I - 1].Name then
        Change.Tags[I] := J;
    if Change.Tags[I] > 0 then Continue;
    Change.Tags[I] := AddTag(Source.Tags[I - 1].Name);
    FState.Tags[Change.Tags[I] - 1].Color := Source.Tags[I - 1].Color;
    { The folders stay behind. }
    FState.Tags[Change.Tags[I] - 1].Hidden := TagIsOff(Source, I);
  end;
  First := PartCount;
  Last := 0;
  SetLength(FState.Parts, First + Length(Source.Parts));
  for I := First to PartCount - 1 do
  begin
    FState.Parts[I] := Source.Parts[I - First];
    Take(FState.Parts[I].Content);
    FState.Parts[I].Box := ContentBox(FState.Parts[I].Content);
    Inc(FLastChange);
    FState.Parts[I].Version := FLastChange;
  end;
  FBoxParts := nil;
  Content := ContentOf(Source);
  Take(Content);
  Inc(FState.LastCurve, Last);
  if (Length(Content.Places) = 1) and (Content.Faces = nil) and (Content.Edges = nil) and
    (Content.Guides = nil) and (Content.Sizes = nil) and (Content.Sections = nil) then
  begin
    SetLength(FState.Places, PlaceCount + 1);
    Result := PlaceCount - 1;
    FState.Places[Result] := Content.Places[0];
    FState.Places[Result].Selected := not Content.Places[0].Hidden and
      not Content.Places[0].Off;
    Exit;
  end;
  { AddPart keeps the numbers of curves as they are. }
  AddPart(False, Name, Content, NoPlace3);
  Result := PlaceCount - 1;
end;

function TSketchModel.PlacedContent(Index: Integer; WithTag: Boolean): TSketchContent;
var
  Place: TSketchPlace;
  J: Integer;
begin
  Place := FState.Places[Index];
  Result := MovedContent(FState.Parts[Place.Part].Content, Place.Place);
  if Place.Paint > 0 then
  begin
    for J := 0 to High(Result.Faces) do
    begin
      if Result.Faces[J].Paint.Front = 0 then
        Result.Faces[J].Paint.Front := Place.Paint;
      if Result.Faces[J].Paint.Back = 0 then
        Result.Faces[J].Paint.Back := Place.Paint;
    end;
    for J := 0 to High(Result.Edges) do
      if Result.Edges[J].Paint = 0 then
        Result.Edges[J].Paint := Place.Paint;
    for J := 0 to High(Result.Places) do
      if Result.Places[J].Paint = 0 then
        Result.Places[J].Paint := Place.Paint;
  end;
  if Place.NoCast or Place.NoReceive then
  begin
    for J := 0 to High(Result.Faces) do
      with Result.Faces[J].Paint do
      begin
        NoCast := NoCast or Place.NoCast;
        NoReceive := NoReceive or Place.NoReceive;
      end;
    for J := 0 to High(Result.Places) do
    begin
      Result.Places[J].NoCast := Result.Places[J].NoCast or Place.NoCast;
      Result.Places[J].NoReceive := Result.Places[J].NoReceive or Place.NoReceive;
    end;
  end;
  if WithTag and (Place.Tag > 0) then
  begin
    for J := 0 to High(Result.Edges) do
      if Result.Edges[J].Tag = 0 then
        Result.Edges[J].Tag := Place.Tag;
    for J := 0 to High(Result.Faces) do
      if Result.Faces[J].Paint.Tag = 0 then
        Result.Faces[J].Paint.Tag := Place.Tag;
    for J := 0 to High(Result.Places) do
      if Result.Places[J].Tag = 0 then
        Result.Places[J].Tag := Place.Tag;
    for J := 0 to High(Result.Guides) do
      if Result.Guides[J].Tag = 0 then
        Result.Guides[J].Tag := Place.Tag;
    for J := 0 to High(Result.Sizes) do
      if Result.Sizes[J].Tag = 0 then
        Result.Sizes[J].Tag := Place.Tag;
    for J := 0 to High(Result.Sections) do
      if Result.Sections[J].Tag = 0 then
        Result.Sections[J].Tag := Place.Tag;
  end;
end;

function TSketchModel.PartContent(Index: Integer): TSketchContent;
begin
  with FState.Places[Index] do
    Result := MovedContent(FState.Parts[Part].Content, Place);
end;

procedure TSketchModel.ReplaceContent(Index: Integer; const Content: TSketchContent);
var
  Part: Integer;
  Back: TPlace3;
begin
  if Index < 0 then
  begin
    FState.Points := System.Copy(Content.Points);
    FState.Edges := System.Copy(Content.Edges);
    FState.Faces := System.Copy(Content.Faces);
    FState.Places := System.Copy(Content.Places);
    FState.Guides := System.Copy(Content.Guides);
    FState.Sizes := System.Copy(Content.Sizes);
    FState.Sections := System.Copy(Content.Sections);
    FTouched := nil;
    Exit;
  end;
  Part := FState.Places[Index].Part;
  if not InvertPlace(FState.Places[Index].Place, Back) then Exit;
  if FState.Parts[Part].IsGroup and (CountPlaces(Part) > 1) then
  begin
    SetLength(FState.Parts, PartCount + 1);
    FState.Parts[PartCount - 1] := FState.Parts[Part];
    Part := PartCount - 1;
    FState.Places[Index].Part := Part;
  end;
  FState.Parts[Part].Content := MovedContent(Content, Back);
  FState.Parts[Part].Box := ContentBox(FState.Parts[Part].Content);
  FState.Parts[Part].Letters := '';
  FState.Parts[Part].Copies := '';
  Inc(FLastChange);
  FState.Parts[Part].Version := FLastChange;
  FBoxParts := nil;
end;

procedure TSketchModel.ErasePlace(Index: Integer);
begin
  FState.Places[Index].Dead := True;
end;

procedure TSketchModel.AddEdges(const Content: TSketchContent);
var
  Needed: array of Boolean;
  I: Integer;
begin
  Needed := nil;
  SetLength(Needed, Length(Content.Edges));
  for I := 0 to High(Needed) do
    Needed[I] := not Content.Edges[I].Dead;
  PutEdges(Content, Vector3(0, 0, 0), Needed);
end;

procedure TSketchModel.FillPlane(const Origin, Normal: TVector3);
var
  Drawn: TIndexes;
  I: Integer;
begin
  Drawn := nil;
  for I := 0 to EdgeCount - 1 do
    if not FState.Edges[I].Dead and
      (Abs(Dot3(Sub3(FState.Points[FState.Edges[I].A], Origin), Normal)) <= SamePlane) and
      (Abs(Dot3(Sub3(FState.Points[FState.Edges[I].B], Origin), Normal)) <= SamePlane) then
      Append(Drawn, I);
  ResolvePlane(Origin, Normal, Drawn, NoChange);
end;

procedure TSketchModel.ExplodeSelected;
var
  Old: TSketchPlaces;
  Contents: array of TSketchContent;
  I: Integer;
begin
  Old := System.Copy(FState.Places);
  Contents := nil;
  SetLength(Contents, Length(Old));
  for I := 0 to High(Old) do
  begin
    Old[I].Selected := Old[I].Selected and not Old[I].Dead and not Old[I].Locked;
    if Old[I].Selected then Contents[I] := PlacedContent(I);
  end;
  SelectNone;
  for I := 0 to High(Old) do
  begin
    if not Old[I].Selected then Continue;
    FState.Places[I].Dead := True;
    Put(Contents[I], Vector3(0, 0, 0), False);
  end;
end;

procedure TSketchModel.MakeUnique;
var
  I, J, Old, New: Integer;
begin
  for I := 0 to PlaceCount - 1 do
  begin
    if not FState.Places[I].Selected or FState.Places[I].Dead then Continue;
    Old := FState.Places[I].Part;
    if CountPlaces(Old) < 2 then Continue;
    New := PartCount;
    SetLength(FState.Parts, New + 1);
    FState.Parts[New] := FState.Parts[Old];
    if not FState.Parts[New].IsGroup then
      FState.Parts[New].Name := FState.Parts[Old].Name + ' #1';
    FBoxParts := nil;
    { Those that were selected together stay the same. }
    for J := I to PlaceCount - 1 do
      if FState.Places[J].Selected and (FState.Places[J].Part = Old) then
        FState.Places[J].Part := New;
  end;
end;

procedure TSketchModel.ReverseSelected;
var
  I: Integer;
  Paint: TFacePaint;
  Map: TTextureMap;
begin
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then
    begin
      { Without a map the picture would lie the other way round now. }
      if TextureOf(I, False, Map) then FState.Faces[I].Paint.FrontMap := Map;
      if TextureOf(I, True, Map) then FState.Faces[I].Paint.BackMap := Map;
      FState.Faces[I].Normal := Scale3(FState.Faces[I].Normal, -1);
      FState.Faces[I].Loops := Reversed(FState.Faces[I].Loops);
      Paint := FState.Faces[I].Paint;
      FState.Faces[I].Paint.Front := Paint.Back;
      FState.Faces[I].Paint.Back := Paint.Front;
      FState.Faces[I].Paint.FrontMap := Paint.BackMap;
      FState.Faces[I].Paint.BackMap := Paint.FrontMap;
      FState.Faces[I].Paint.FrontProjected := Paint.BackProjected;
      FState.Faces[I].Paint.BackProjected := Paint.FrontProjected;
    end;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected then
      FState.Sections[I].Normal := Scale3(FState.Sections[I].Normal, -1);
end;

{ Materials and tags }

function TSketchModel.GetTag(Index: Integer): TSketchTag;
begin
  Result := FState.Tags[Index - 1];
end;

function TSketchModel.TagCount: Integer;
begin
  Result := Length(FState.Tags);
end;

function TSketchModel.IsOff(Tag: Integer): Boolean;
begin
  { The contents of a body that is made from others come without the tags. }
  Result := (Tag > 0) and (Tag <= Length(FState.Tags)) and TagIsOff(FState, Tag);
end;

function TSketchModel.IsFolderOff(Folder: Integer): Boolean;
begin
  Result := FolderIsOff(FState, Folder);
end;

function TSketchModel.GetTagFolder(Index: Integer): TSketchTagFolder;
begin
  Result := FState.TagFolders[Index - 1];
end;

function TSketchModel.TagFolderCount: Integer;
begin
  Result := Length(FState.TagFolders);
end;

function TSketchModel.TagColor(Tag: Integer): LongWord;
begin
  if (Tag > 0) and (Tag <= Length(FState.Tags)) then
    Result := FState.Tags[Tag - 1].Color
  else
    Result := FState.UntaggedColor;
end;

procedure TSketchModel.SetUntaggedColor(Color: LongWord);
begin
  FState.UntaggedColor := Color;
  ChangeContents(Default(TContentChange));
end;

function TSketchModel.PatternOf(Tag: Integer): TLinePattern;
begin
  Result := lpSolid;
  if (Tag > 0) and (Tag <= Length(FState.Tags)) then
    Result := FState.Tags[Tag - 1].Pattern;
end;

function TSketchModel.ChangeContent(var Content: TSketchContent;
  const Change: TContentChange): Boolean;
var
  I, Tag, Front, Back: Integer;

  function NewTag(Tag: Integer): Integer;
  begin
    Result := Tag;
    if Change.Tags <> nil then Result := Change.Tags[Tag];
  end;

  function NewMaterial(Material: Integer): Integer;
  begin
    Result := Material;
    if Change.Materials <> nil then Result := Change.Materials[Material];
  end;

  procedure Prepare;
  begin
    if Result then Exit;
    Result := True;
    Content.Edges := System.Copy(Content.Edges);
    Content.Faces := System.Copy(Content.Faces);
    Content.Places := System.Copy(Content.Places);
    Content.Guides := System.Copy(Content.Guides);
    Content.Sizes := System.Copy(Content.Sizes);
    Content.Sections := System.Copy(Content.Sections);
  end;

begin
  Result := False;
  for I := 0 to High(Content.Edges) do
  begin
    Tag := NewTag(Content.Edges[I].Tag);
    Front := NewMaterial(Content.Edges[I].Paint);
    if (Tag = Content.Edges[I].Tag) and (IsOff(Tag) = Content.Edges[I].Off) and
      (PatternOf(Tag) = Content.Edges[I].Pattern) and
      (Front = Content.Edges[I].Paint) then Continue;
    Prepare;
    Content.Edges[I].Paint := Front;
    Content.Edges[I].Tag := Tag;
    Content.Edges[I].Off := IsOff(Tag);
    Content.Edges[I].Pattern := PatternOf(Tag);
    if IsOff(Tag) then Content.Edges[I].Selected := False;
  end;
  for I := 0 to High(Content.Faces) do
  begin
    Tag := NewTag(Content.Faces[I].Paint.Tag);
    Front := NewMaterial(Content.Faces[I].Paint.Front);
    Back := NewMaterial(Content.Faces[I].Paint.Back);
    if (Tag = Content.Faces[I].Paint.Tag) and (IsOff(Tag) = Content.Faces[I].Paint.Off) and
      (Front = Content.Faces[I].Paint.Front) and (Back = Content.Faces[I].Paint.Back) and
      ((Change.Stretched = 0) or ((Front <> Change.Stretched) and
      (Back <> Change.Stretched))) then Continue;
    Prepare;
    if IsOff(Tag) then Content.Faces[I].Selected := False;
    with Content.Faces[I] do
    begin
      Paint.Tag := Tag;
      Paint.Off := IsOff(Tag);
      Paint.Front := Front;
      Paint.Back := Back;
      if Front = 0 then Paint.FrontMap := nil;
      if Back = 0 then Paint.BackMap := nil;
      if (Change.Stretched > 0) and (Front = Change.Stretched) then
        Paint.FrontMap := StretchedMap(Paint.FrontMap, Change.Across, Change.Up);
      if (Change.Stretched > 0) and (Back = Change.Stretched) then
        Paint.BackMap := StretchedMap(Paint.BackMap, Change.Across, Change.Up);
    end;
  end;
  for I := 0 to High(Content.Places) do
  begin
    Tag := NewTag(Content.Places[I].Tag);
    Front := NewMaterial(Content.Places[I].Paint);
    if (Tag = Content.Places[I].Tag) and (IsOff(Tag) = Content.Places[I].Off) and
      (Front = Content.Places[I].Paint) then Continue;
    Prepare;
    Content.Places[I].Tag := Tag;
    Content.Places[I].Off := IsOff(Tag);
    Content.Places[I].Paint := Front;
    if IsOff(Tag) then Content.Places[I].Selected := False;
  end;
  for I := 0 to High(Content.Guides) do
  begin
    Tag := NewTag(Content.Guides[I].Tag);
    if (Tag = Content.Guides[I].Tag) and (IsOff(Tag) = Content.Guides[I].Off) then Continue;
    Prepare;
    Content.Guides[I].Tag := Tag;
    Content.Guides[I].Off := IsOff(Tag);
    if IsOff(Tag) then Content.Guides[I].Selected := False;
  end;
  for I := 0 to High(Content.Sizes) do
  begin
    Tag := NewTag(Content.Sizes[I].Tag);
    Front := NewMaterial(Content.Sizes[I].Paint);
    if (Tag = Content.Sizes[I].Tag) and (IsOff(Tag) = Content.Sizes[I].Off) and
      (Front = Content.Sizes[I].Paint) then Continue;
    Prepare;
    Content.Sizes[I].Paint := Front;
    Content.Sizes[I].Tag := Tag;
    Content.Sizes[I].Off := IsOff(Tag);
    if IsOff(Tag) then Content.Sizes[I].Selected := False;
  end;
  for I := 0 to High(Content.Sections) do
  begin
    Tag := NewTag(Content.Sections[I].Tag);
    if (Tag = Content.Sections[I].Tag) and (IsOff(Tag) = Content.Sections[I].Off) then Continue;
    Prepare;
    Content.Sections[I].Tag := Tag;
    Content.Sections[I].Off := IsOff(Tag);
    if IsOff(Tag) then Content.Sections[I].Selected := False;
  end;
end;

procedure TSketchModel.ChangeContents(const Change: TContentChange);
var
  Content: TSketchContent;
  I: Integer;
begin
  Content := ContentOf(FState);
  if ChangeContent(Content, Change) then
  begin
    FState.Edges := Content.Edges;
    FState.Faces := Content.Faces;
    FState.Places := Content.Places;
    FState.Guides := Content.Guides;
    FState.Sizes := Content.Sizes;
    FState.Sections := Content.Sections;
  end;
  for I := 0 to OpenCount - 1 do
    ChangeContent(FState.Open[I].Outer, Change);
  for I := 0 to PartCount - 1 do
    if ChangeContent(FState.Parts[I].Content, Change) then
    begin
      Inc(FLastChange);
      FState.Parts[I].Version := FLastChange;
    end;
  FBoxParts := nil;
end;

function TSketchModel.AddMaterial(const Material: TSketchMaterial): Integer;
begin
  SetLength(FState.Materials, MaterialCount + 1);
  Result := MaterialCount;
  FState.Materials[Result - 1] := Material;
  FState.Materials[Result - 1].Name := FreeName(FState.Materials, Result - 1, Material.Name);
end;

procedure TSketchModel.ChangeMaterial(Index: Integer; const Material: TSketchMaterial);
var
  Change: TContentChange;
  Old: TSketchMaterial;
  I: Integer;
begin
  Old := FState.Materials[Index - 1];
  FState.Materials[Index - 1] := Material;
  FState.Materials[Index - 1].Name := FreeName(FState.Materials, Index - 1, Material.Name);
  if ((Old.Image <> nil) = (Material.Image <> nil)) and (Old.Width = Material.Width) and
    (Old.Height = Material.Height) then Exit;
  if (Old.Image <> nil) and (Material.Image <> nil) then
  begin
    Change := Default(TContentChange);
    Change.Stretched := Index;
    Change.Across := Material.Width / Old.Width;
    Change.Up := Material.Height / Old.Height;
    ChangeContents(Change);
  end;
  { Faces without a map have the size of the picture in their triangles, also those that get
    the material from outside. }
  for I := 0 to PartCount - 1 do
  begin
    Inc(FLastChange);
    FState.Parts[I].Version := FLastChange;
  end;
  for I := 0 to OpenCount - 1 do
    FState.Open[I].Outer.Faces := System.Copy(FState.Open[I].Outer.Faces);
end;

procedure TSketchModel.RemoveMaterial(Index: Integer);
var
  Change: TContentChange;
begin
  Change := Default(TContentChange);
  Change.Materials := Without(MaterialCount, Index);
  System.Delete(FState.Materials, Index - 1, 1);
  ChangeContents(Change);
end;

function TSketchModel.FindMaterial(const Name: string): Integer;
begin
  for Result := 1 to MaterialCount do
    if FState.Materials[Result - 1].Name = Name then Exit;
  Result := 0;
end;

function TSketchModel.FindSame(const Material: TSketchMaterial): Integer;
begin
  Result := 0;
  if Material.Name <> '' then
    Result := FindMaterial(Material.Name);
  if (Result > 0) and not SameMaterial(FState.Materials[Result - 1], Material) then
    Result := 0;
end;

function TSketchModel.AllMaterials: TSketchMaterials;
begin
  Result := System.Copy(FState.Materials);
end;

function TSketchModel.OpenMap(Level: Integer; const Normal: TVector3;
  Material: Integer): TTextureMap;
var
  Home: TPlace3;
begin
  if (Level > 0) and InvertPlace(FState.Open[Level - 1].World, Home) then
    Result := MovedMap(PlainMap(PlaceNormal(Home, Normal), FState.Materials[Material - 1]),
      Home)
  else
    Result := PlainMap(Normal, FState.Materials[Material - 1]);
end;

procedure TSketchModel.PaintSide(var Paint: TFacePaint; const Normal: TVector3;
  Material: Integer; Back: Boolean);
var
  Map: TTextureMap;
begin
  Map := nil;
  if (OpenCount > 0) and (Material > 0) and (FState.Materials[Material - 1].Image <> nil) then
    Map := OpenMap(OpenCount, Normal, Material);
  if Back then
  begin
    Paint.Back := Material;
    Paint.BackMap := Map;
    Paint.BackProjected := False;
  end
  else
  begin
    Paint.Front := Material;
    Paint.FrontMap := Map;
    Paint.FrontProjected := False;
  end;
end;

procedure TSketchModel.PaintFace(Face, Material: Integer; Back: Boolean);
begin
  PaintSide(FState.Faces[Face].Paint, FState.Faces[Face].Normal, Material, Back);
end;

function TSketchModel.TextureOf(Face: Integer; Back: Boolean; out Map: TTextureMap): Boolean;
var
  Material: Integer;
begin
  if Back then
  begin
    Material := FState.Faces[Face].Paint.Back;
    Map := FState.Faces[Face].Paint.BackMap;
  end
  else
  begin
    Material := FState.Faces[Face].Paint.Front;
    Map := FState.Faces[Face].Paint.FrontMap;
  end;
  Result := (Material > 0) and (FState.Materials[Material - 1].Image <> nil);
  if not Result then
    Map := nil
  else if Map = nil then
    Map := OpenMap(OpenCount, FState.Faces[Face].Normal, Material);
end;

procedure TSketchModel.PlaceTexture(Face: Integer; Back: Boolean; const Map: TTextureMap);
begin
  if Back then
    FState.Faces[Face].Paint.BackMap := Map
  else
    FState.Faces[Face].Paint.FrontMap := Map;
end;

function TSketchModel.IsProjected(Face: Integer; Back: Boolean): Boolean;
begin
  if Back then
    Result := FState.Faces[Face].Paint.BackProjected
  else
    Result := FState.Faces[Face].Paint.FrontProjected;
end;

procedure TSketchModel.ProjectTexture(Face: Integer; Back, Value: Boolean);
var
  Map: TTextureMap;
  Normal, Row: TVector3;
  Way: Double;
  I: Integer;
begin
  if not TextureOf(Face, Back, Map) then Exit;
  if Back then
    FState.Faces[Face].Paint.BackProjected := Value
  else
    FState.Faces[Face].Paint.FrontProjected := Value;
  if Value then Exit;
  { The same picture on this face, but with nothing that comes from across it }
  Normal := FState.Faces[Face].Normal;
  Map := System.Copy(Map);
  for I := 0 to 2 do
  begin
    Row := Vector3(Map[I * 4], Map[I * 4 + 1], Map[I * 4 + 2]);
    Way := Dot3(Row, Normal);
    Row := Sub3(Row, Scale3(Normal, Way));
    Map[I * 4] := Row.X;
    Map[I * 4 + 1] := Row.Y;
    Map[I * 4 + 2] := Row.Z;
    Map[I * 4 + 3] := Map[I * 4 + 3] +
      Way * Dot3(Normal, FState.Points[FState.Faces[Face].Loops[0][0]]);
  end;
  PlaceTexture(Face, Back, Map);
end;

{ The other way around: the edges of each face }
function EdgesOfFaces(const Around: TIndexLists; NumFaces: Integer): TIndexLists;
var
  I, J: Integer;
begin
  Result := nil;
  SetLength(Result, NumFaces);
  for I := 0 to High(Around) do
    for J := 0 to High(Around[I]) do
      Append(Result[Around[I][J]], I);
end;

function TSketchModel.FacesLike(Face: Integer; Back, Whole: Boolean): TIndexes;
var
  Around, Sides: TIndexLists;
  Found: array of Boolean;
  Waiting: TIndexes;
  I, J, Next, Last, Wanted: Integer;

  { Either side counts, as nobody sees at once which one is the front. }
  function IsLike(Index: Integer): Boolean;
  begin
    with FState.Faces[Index] do
      Result := not Dead and ((Wanted > 0) and ((Paint.Front = Wanted) or
        (Paint.Back = Wanted)) or (Wanted = 0) and (Paint.Front = 0));
  end;

begin
  Wanted := FState.Faces[Face].Paint.Front;
  if Back then Wanted := FState.Faces[Face].Paint.Back;
  Found := nil;
  SetLength(Found, FaceCount);
  Found[Face] := True;
  Around := AllFacesAt;
  Sides := EdgesOfFaces(Around, FaceCount);
  Waiting := nil;
  SetLength(Waiting, FaceCount);
  Waiting[0] := Face;
  Last := 0;
  Next := 0;
  while Next <= Last do
  begin
    for I in Sides[Waiting[Next]] do
      for J in Around[I] do
        if not Found[J] and (Whole or IsLike(J)) then
        begin
          Found[J] := True;
          Inc(Last);
          Waiting[Last] := J;
        end;
    Inc(Next);
  end;
  Result := nil;
  for I := 0 to High(Found) do
    if Found[I] and ((I = Face) or IsLike(I)) then Append(Result, I);
end;

{ How far along a round and how high above its lower end a point is, as X and Y. Each edge of
  the arc counts with the length of the arc over it. }
function TSketchModel.UnrollFaces(const Faces: TIndexes; Back: Boolean;
  const Around: TIndexLists; out Places: TPlaces3): Boolean;
var
  I, J, K, Face, Edge, First, Last, Curve: Integer;
  Round: TSketchRound;
  IsRound: Boolean;
  Starts: array of Double;
  Froms, Ups: TVectors;
  Lows: array of Double;
  Index: TIndexes;
  Up, Across, Way, Side, P: TVector3;
  Low, Long, S, T, Step: Double;

  { The same for every cylinder along the same line, whichever way its arcs go }
  function Upward(const V: TVector3): TVector3;
  begin
    Result := V;
    if (V.Z < -1e-6) or (Abs(V.Z) <= 1e-6) and ((V.Y < -1e-6) or
      (Abs(V.Y) <= 1e-6) and (V.X < 0)) then Result := Scale3(V, -1);
  end;

begin
  Places := nil;
  SetLength(Places, Length(Faces));
  Ups := nil;
  SetLength(Ups, Length(Faces));
  Lows := nil;
  SetLength(Lows, Length(Faces));
  Index := nil;
  SetLength(Index, FaceCount);
  for I := 0 to High(Index) do
    Index[I] := -1;
  for I := 0 to High(Faces) do
  begin
    Index[Faces[I]] := I;
    Lows[I] := Infinity;
  end;
  Curve := 0;
  IsRound := False;
  First := 0;
  Low := Infinity;
  Up := Vector3(0, 0, 0);
  for Edge := 0 to EdgeCount - 1 do
  begin
    if FState.Edges[Edge].Dead or (FState.Edges[Edge].Curve <= 0) then
    begin
      Curve := 0;
      Continue;
    end;
    if FState.Edges[Edge].Curve <> Curve then
    begin
      Curve := FState.Edges[Edge].Curve;
      Last := Edge;
      while (Last < EdgeCount - 1) and (FState.Edges[Last + 1].Curve = Curve) do Inc(Last);
      IsRound := False;
      for K := Edge to Last do
        for J := 0 to High(Around[K]) do
          IsRound := IsRound or (Index[Around[K][J]] >= 0);
      IsRound := IsRound and FindRound(Edge, Round);
      if not IsRound then Continue;
      First := Edge;
      Up := Upward(Round.Normal);
      Low := Dot3(Round.Center, Up);
      Starts := nil;
      SetLength(Starts, Last - First + 2);
      Froms := nil;
      SetLength(Froms, Last - First + 2);
      { The end of the first edge that the second one does not have }
      with FState.Edges[First] do
        if (A = FState.Edges[First + 1].A) or (A = FState.Edges[First + 1].B) then
          K := B
        else
          K := A;
      for I := First to Last do
      begin
        Froms[I - First] := FState.Points[K];
        if FState.Edges[I].A = K then K := FState.Edges[I].B else K := FState.Edges[I].A;
        Froms[I - First + 1] := FState.Points[K];
        Long := Length3(Sub3(FState.Points[K], Froms[I - First]));
        Starts[I - First + 1] := Starts[I - First] +
          2 * Round.Radius * ArcSin(Min(1, Long / 2 / Round.Radius));
      end;
    end;
    if not IsRound then Continue;
    for J := 0 to High(Around[Edge]) do
    begin
      Face := Index[Around[Edge][J]];
      if (Face < 0) or (Low >= Lows[Face] - SamePoint) then Continue;
      Side := FState.Faces[Faces[Face]].Normal;
      if Back then Side := Scale3(Side, -1);
      if Abs(Dot3(Side, Up)) > 1e-4 then Continue;
      Lows[Face] := Low;
      Ups[Face] := Up;
      Across := Normalize3(Cross3(Up, Side));
      K := Edge - First;
      Way := Sub3(Froms[K + 1], Froms[K]);
      Step := (Starts[K + 1] - Starts[K]) / Max(Length3(Way), SamePoint);
      P := Froms[K];
      S := Starts[K];
      if Dot3(Way, Across) < 0 then
      begin
        P := Froms[K + 1];
        S := Starts[High(Starts)] - Starts[K + 1];
      end;
      Places[Face].X := Vector3(Across.X * Step, Up.X, 0);
      Places[Face].Y := Vector3(Across.Y * Step, Up.Y, 0);
      Places[Face].Z := Vector3(Across.Z * Step, Up.Z, 0);
      Places[Face].Origin := Vector3(S - Dot3(P, Across) * Step, 0, 0);
    end;
  end;
  { All of them begin where the lowest one does. }
  Result := Faces <> nil;
  for I := 0 to High(Faces) do
  begin
    if IsInfinite(Lows[I]) then Exit(False);
    T := Lows[I];
    for J := 0 to High(Faces) do
      if Dot3(Ups[I], Ups[J]) > 0.999999 then T := Min(T, Lows[J]);
    Places[I].Origin.Y := -T;
  end;
end;

procedure TSketchModel.PaintFaces(const Faces: TIndexes; Material: Integer; Back: Boolean);
begin
  PaintFaces(Faces, Material, Back, Default(TTextureSample));
end;

procedure TSketchModel.PaintFaces(const Faces: TIndexes; Material: Integer; Back: Boolean;
  const Sample: TTextureSample; First: Integer);
var
  Around, Sides: TIndexLists;
  Firsts, Group: TIndexes;
  { What is to be painted and was not yet }
  Wanted: array of Boolean;
  Sheet: TTextureMap;

  function SideOf(Face: Integer): TVector3;
  begin
    Result := FState.Faces[Face].Normal;
    if Back then Result := Scale3(Result, -1);
  end;

  { The map goes on behind an edge as if the face were turned around it into the plane of the
    one before. }
  function Unfolded(const Map: TTextureMap; const A, B, Before, After: TVector3): TTextureMap;
  var
    Axis: TVector3;
    Angle: Double;
    Turn: TPlace3;
  begin
    Axis := Normalize3(Sub3(B, A));
    Angle := ArcTan2(Dot3(Axis, Cross3(After, Before)), Dot3(After, Before));
    Turn.X := Rotate3(Vector3(1, 0, 0), Axis, Angle);
    Turn.Y := Rotate3(Vector3(0, 1, 0), Axis, Angle);
    Turn.Z := Rotate3(Vector3(0, 0, 1), Axis, Angle);
    Turn.Origin := Vector3(0, 0, 0);
    Turn.Origin := Sub3(A, PlacePoint(Turn, A));
    Result := MovedMap(Map, Turn);
  end;

  function MeetsSample(Face: Integer; out A, B: TVector3): Boolean;
  var
    I, J, N: Integer;
    Points: TVectors;
    P, Q: TVector3;
  begin
    Points := FaceVectors(Face);
    N := Length(Sample.Outline);
    for I := 0 to High(Points) do
    begin
      A := Points[I];
      B := Points[(I + 1) mod Length(Points)];
      for J := 0 to N - 1 do
      begin
        P := Sample.Outline[J];
        Q := Sample.Outline[(J + 1) mod N];
        if (Length3(Sub3(A, P)) <= SamePoint) and (Length3(Sub3(B, Q)) <= SamePoint) or
          (Length3(Sub3(A, Q)) <= SamePoint) and (Length3(Sub3(B, P)) <= SamePoint) then
          Exit(True);
      end;
    end;
    Result := False;
  end;

  procedure PaintGroup;
  var
    Rolls: TPlaces3;
    IsRolled: Boolean;
    I, J, K, Start, Next, Last: Integer;
    Waiting: TIndexes;
    Flat: TPlace3;
    U, V, A, B: TVector3;
    Map: TTextureMap;
  begin
    { The sides of a prism are faces of their own. }
    IsRolled := (Length(Group) > 1) and
      UnrollFaces(Group, Back and (Sample.Map <> nil), Around, Rolls);
    if Sample.Map = nil then
    begin
      if not IsRolled then Exit;
      for I := 0 to High(Group) do
      begin
        { As large as on a flat face, also in a part that is open and scaled }
        Map := OpenMap(OpenCount, FState.Faces[Group[I]].Normal, Material);
        Map := TTextureMap.Create(Length3(Vector3(Map[0], Map[1], Map[2])), 0, 0, 0,
          0, Length3(Vector3(Map[4], Map[5], Map[6])), 0, 0, 0, 0, 0, 1);
        PlaceTexture(Group[I], Back, MovedMap(Map, Rolls[I]));
      end;
      Exit;
    end;
    Start := 0;
    for I := 0 to High(Group) do
      if Group[I] = First then Start := I;
    J := Start;
    for I := High(Group) downto 0 do
      if MeetsSample(Group[(Start + I) mod Length(Group)], A, B) then
        J := (Start + I) mod Length(Group);
    Start := Group[J];
    if MeetsSample(Start, A, B) then
      PlaceTexture(Start, Back, Unfolded(Sample.Map, A, B, Sample.Normal, SideOf(Start)))
    else if IsRolled then
    begin
      for I := 0 to High(Group) do
        PlaceTexture(Group[I], Back, MovedMap(Sheet, Rolls[I]));
      Exit;
    end
    else
    begin
      PlaneAxes(SideOf(Start), U, V);
      Flat.X := Vector3(U.X, V.X, 0);
      Flat.Y := Vector3(U.Y, V.Y, 0);
      Flat.Z := Vector3(U.Z, V.Z, 0);
      Flat.Origin := Vector3(0, 0, 0);
      PlaceTexture(Start, Back, MovedMap(Sheet, Flat));
    end;
    if Length(Group) = 1 then Exit;
    if Sides = nil then Sides := EdgesOfFaces(Around, FaceCount);
    Waiting := nil;
    SetLength(Waiting, Length(Group));
    Waiting[0] := Start;
    Wanted[Start] := False;
    Last := 0;
    Next := 0;
    while Next <= Last do
    begin
      K := Waiting[Next];
      Inc(Next);
      TextureOf(K, Back, Map);
      for I in Sides[K] do
        for J in Around[I] do
          if Wanted[J] and (Firsts[J] = Firsts[K]) then
          begin
            PlaceTexture(J, Back, Unfolded(Map, FState.Points[FState.Edges[I].A],
              FState.Points[FState.Edges[I].B], SideOf(K), SideOf(J)));
            Wanted[J] := False;
            Inc(Last);
            Waiting[Last] := J;
          end;
    end;
  end;

var
  I: Integer;
  Lay: TPlace3;
  Groups: TIndexLists;
begin
  for I := 0 to High(Faces) do
    PaintFace(Faces[I], Material, Back);
  if (Material = 0) or (FState.Materials[Material - 1].Image = nil) then Exit;
  if Sample.Projected then
  begin
    for I := 0 to High(Faces) do
    begin
      PlaceTexture(Faces[I], Back, Sample.Map);
      if Back then
        FState.Faces[Faces[I]].Paint.BackProjected := True
      else
        FState.Faces[Faces[I]].Paint.FrontProjected := True;
    end;
    Exit;
  end;
  if Sample.Map <> nil then
  begin
    { The picture as it lies in the plane of the other face, from its own origin }
    Lay.Z := Sample.Normal;
    PlaneAxes(Lay.Z, Lay.X, Lay.Y);
    Lay.Origin := Scale3(Lay.Z, Dot3(Lay.Z, Sample.Outline[0]));
    Sheet := MovedMap(Sample.Map, Lay);
  end;
  Around := AllFacesAt;
  Firsts := AllSurfaces;
  Sides := nil;
  Wanted := nil;
  SetLength(Wanted, FaceCount);
  Groups := nil;
  SetLength(Groups, FaceCount);
  for I in Faces do
  begin
    Wanted[I] := True;
    Append(Groups[Firsts[I]], I);
  end;
  for I := 0 to High(Groups) do
  begin
    Group := Groups[I];
    if Group <> nil then PaintGroup;
  end;
end;

procedure TSketchModel.PaintPlace(Index, Material: Integer);
begin
  FState.Places[Index].Paint := Material;
end;

procedure TSketchModel.HatchPlace(Index: Integer; const Hatch: TSketchHatches);
begin
  FState.Places[Index].Hatch := Hatch;
end;

procedure TSketchModel.HatchSelected(const Hatch: TSketchHatches);
var
  I: Integer;
begin
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Dead then
      FState.Places[I].Hatch := Hatch;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected and not FState.Sections[I].Dead then
      FState.Sections[I].Hatch := Hatch;
end;

function TSketchModel.FindHatch(out Hatch: TSketchHatches): Boolean;
var
  I: Integer;
begin
  Hatch := nil;
  Result := True;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Dead then
    begin
      Hatch := FState.Places[I].Hatch;
      Exit;
    end;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected and not FState.Sections[I].Dead then
    begin
      Hatch := FState.Sections[I].Hatch;
      Exit;
    end;
  Result := False;
end;

function TSketchModel.HatchOf(const Item: TSketchPlace): TSketchHatches;
begin
  Result := Item.Hatch;
  if (Result = nil) and (Item.Paint > 0) then
    Result := FState.Materials[Item.Paint - 1].Hatch;
end;

function TSketchModel.Hatches: TSketchHatches;
begin
  Result := HatchesOf(FState);
end;

procedure TSketchModel.ReplaceHatch(const Old, New: TSketchHatch);
var
  Fresh: TSketchHatches;
  I: Integer;

  function Has(const Hatch: TSketchHatches): Boolean;
  begin
    Result := (Hatch <> nil) and SameHatch(Hatch[0], Old);
  end;

  { States for Undo can have the same lists. }
  procedure ReplaceIn(var Places: TSketchPlaces; var Sections: TSketchSections);
  var
    I: Integer;
    Copied: Boolean;
  begin
    Copied := False;
    for I := 0 to High(Places) do
      if Has(Places[I].Hatch) then
      begin
        if not Copied then Places := System.Copy(Places);
        Copied := True;
        Places[I].Hatch := Fresh;
      end;
    Copied := False;
    for I := 0 to High(Sections) do
      if Has(Sections[I].Hatch) then
      begin
        if not Copied then Sections := System.Copy(Sections);
        Copied := True;
        Sections[I].Hatch := Fresh;
      end;
  end;

  procedure ReplaceStyle(var Style: TSketchStyle);
  begin
    if not Has(Style.Hatch) then Exit;
    Style.Hatch := Fresh;
    Style.CutColor := New.Color;
  end;

begin
  Fresh := [New];
  FState.Materials := System.Copy(FState.Materials);
  FState.Parts := System.Copy(FState.Parts);
  FState.Open := System.Copy(FState.Open);
  FState.Scenes := System.Copy(FState.Scenes);
  for I := 0 to High(FState.Materials) do
    if Has(FState.Materials[I].Hatch) then FState.Materials[I].Hatch := Fresh;
  ReplaceIn(FState.Places, FState.Sections);
  for I := 0 to High(FState.Open) do
    ReplaceIn(FState.Open[I].Outer.Places, FState.Open[I].Outer.Sections);
  for I := 0 to High(FState.Parts) do
    ReplaceIn(FState.Parts[I].Content.Places, FState.Parts[I].Content.Sections);
  ReplaceStyle(FState.View.Style);
  for I := 0 to High(FState.Scenes) do
    ReplaceStyle(FState.Scenes[I].View.Style);
  Inc(FLastChange);
end;

procedure TSketchModel.PaintEdge(Edge, Material: Integer);
begin
  FState.Edges[Edge].Paint := Material;
end;

procedure TSketchModel.PaintSize(Size, Material: Integer);
begin
  FState.Sizes[Size].Paint := Material;
end;

procedure TSketchModel.RepaintFaces(OnlySelected: Boolean; Change: TRepaintEvent);

  procedure Repaint(const Points: TVectors; var Faces: TSketchFaces;
    const Places: TSketchPlaces; const World: TPlace3; Within: Boolean);
  var
    I: Integer;
    Look: TFacePaint;
    Content: TSketchContent;
    Fresh: TSketchFaces;
  begin
    Fresh := nil;
    for I := 0 to High(Faces) do
      with Faces[I] do
      begin
        if Dead or Hidden or Paint.Off or not (Within or Selected) then Continue;
        Look := Paint;
        if not Change(Points, Faces[I], World, Look) then Continue;
        { States for Undo can have the same list. }
        if Fresh = nil then Fresh := System.Copy(Faces);
        Fresh[I].Paint := Look;
      end;
    if Fresh <> nil then Faces := Fresh;
    for I := 0 to High(Places) do
      with Places[I] do
      begin
        if Dead or not IsShown(Places[I]) or not (Within or Selected) then Continue;
        Content := FState.Parts[Part].Content;
        Fresh := Content.Faces;
        Repaint(Content.Points, Content.Faces, Content.Places, PlaceInside(World, Place),
          True);
        if Pointer(Fresh) = Pointer(Content.Faces) then Continue;
        FState.Parts[Part].Content.Faces := Content.Faces;
        Inc(FLastChange);
        FState.Parts[Part].Version := FLastChange;
      end;
  end;

begin
  FState.Parts := System.Copy(FState.Parts);
  Repaint(FState.Points, FState.Faces, FState.Places, NoPlace3, not OnlySelected);
end;

procedure TSketchModel.PaintSelected(Material: Integer; Back: Boolean);
begin
  PaintSelected(Material, Back, Default(TTextureSample));
end;

procedure TSketchModel.PaintSelected(Material: Integer; Back: Boolean;
  const Sample: TTextureSample);
var
  I: Integer;
  Found: TIndexes;
begin
  Found := nil;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected and not FState.Faces[I].Dead then Append(Found, I);
  PaintFaces(Found, Material, Back, Sample);
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected and not FState.Edges[I].Dead then
      PaintEdge(I, Material);
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Dead and
      not FState.Places[I].Locked then
      PaintPlace(I, Material);
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected and not FState.Sizes[I].Dead then
      PaintSize(I, Material);
end;

function TSketchModel.MaterialAt(const Ray: TRay3): Integer;
var
  Sample: TTextureSample;
begin
  Result := MaterialAt(Ray, Sample);
end;

function TSketchModel.MaterialAt(const Ray: TRay3; out Sample: TTextureSample): Integer;
var
  World, Home: TPlace3;
  Map, Plain: TTextureMap;
  Back: Boolean;
  I: Integer;
  Within: TSketchContent;
  Way, PlaceWay: Double;
  Look, Inner: TRay3;
  Normal: TVector3;
  Face, Index, Base: Integer;
  Start, Stop: Double;
  Plane: TCutPlane;
begin
  Sample := Default(TTextureSample);
  if not CutRay(Ray, OpenCount, Start, Stop) then Exit(-1);
  Within := ContentOf(FState);
  World := NoPlace3;
  Look := Ray;
  Base := 0;
  repeat
    Face := ContentFaceAt(Within, Look, Way, Start, IsSeen(True));
    if Way > Stop then Face := -1;
    Index := NearestPlace(Self, Within.Places, -1, Look, Start, Stop, PlaceWay, Normal);
    if (Index < 0) or ((Face >= 0) and (Way <= PlaceWay)) then Break;
    if Within.Places[Index].Paint > 0 then Base := Within.Places[Index].Paint;
    if not RayInside(Look, TurnedPlace(Within.Places[Index], Look), Inner) then Break;
    World := PlaceInside(World, TurnedPlace(Within.Places[Index], Look));
    Look := Inner;
    Within := FState.Parts[Within.Places[Index].Part].Content;
    if CutOf(Within, Plane) and not CutWay(Plane, Look, Start, Stop) then Exit(-1);
  until False;
  if Face < 0 then Exit(-1);
  with Within.Faces[Face] do
  begin
    Back := Dot3(Normal, Look.Direction) > 0;
    Result := Paint.Front;
    Map := Paint.FrontMap;
    Sample.Projected := Paint.FrontProjected;
    if Back then
    begin
      Result := Paint.Back;
      Map := Paint.BackMap;
      Sample.Projected := Paint.BackProjected;
    end;
    if Result = 0 then Exit(Base);
    if (FState.Materials[Result - 1].Image = nil) or ((Map = nil) and
      not Sample.Projected) or not InvertPlace(World, Home) then Exit;
    Plain := PlainMap(Normal, FState.Materials[Result - 1]);
    if Map = nil then Map := Plain;
    Map := MovedMap(Map, Home);
    { In a part that is open the plain one was written down. }
    if Within.Faces = FState.Faces then Plain := OpenMap(OpenCount, Normal, Result);
    if not Sample.Projected and SameNumbers(Map, Plain) then Exit;
    Sample.Map := Map;
    Sample.Normal := Normalize3(PlaceNormal(World, Normal));
    if Back then Sample.Normal := Scale3(Sample.Normal, -1);
    SetLength(Sample.Outline, Length(Loops[0]));
    for I := 0 to High(Sample.Outline) do
      Sample.Outline[I] := PlacePoint(World, Within.Points[Loops[0][I]]);
  end;
  { On a face that is not across it, the map can only come from a projection. }
  Sample.Projected := Sample.Projected or not LiesOn(Sample.Map, Sample.Normal);
end;

function NextTagColor(const State: TSketchState): LongWord;
const
  Colors: array[0..11] of LongWord = ($3C78E6, $3CB44B, $C88C32, $1EC8F0, $A046B4, $B4B428,
    $8246E6, $2896A0, $E68278, $5A5AAA, $78BE96, $96A0AA);
var
  I, J, Count, Least: Integer;
begin
  Result := Colors[0];
  Least := MaxInt;
  for I := 0 to High(Colors) do
  begin
    Count := 0;
    for J := 0 to High(State.Tags) do
      if State.Tags[J].Color = Colors[I] then Inc(Count);
    if Count >= Least then Continue;
    Least := Count;
    Result := Colors[I];
  end;
end;

function TSketchModel.AddTag(const Name: string): Integer;
begin
  SetLength(FState.Tags, TagCount + 1);
  Result := TagCount;
  FState.Tags[Result - 1].Name := Name;
  FState.Tags[Result - 1].Hidden := False;
  FState.Tags[Result - 1].Pattern := lpSolid;
  FState.Tags[Result - 1].Color := NextTagColor(FState);
  FState.Tags[Result - 1].Folder := 0;
end;

procedure TSketchModel.ChangeTag(Index: Integer; const Tag: TSketchTag);
begin
  FState.Tags[Index - 1] := Tag;
  ChangeContents(Default(TContentChange));
end;

procedure TSketchModel.RemoveTag(Index: Integer);
var
  Change: TContentChange;
  Hidden: TArray<Integer>;
  I, J, Tag: Integer;
begin
  Change := Default(TContentChange);
  Change.Tags := Without(TagCount, Index);
  System.Delete(FState.Tags, Index - 1, 1);
  ChangeContents(Change);
  for I := 0 to High(FState.Scenes) do
  begin
    Hidden := nil;
    for J := 0 to High(FState.Scenes[I].HiddenTags) do
    begin
      Tag := Change.Tags[FState.Scenes[I].HiddenTags[J]];
      if Tag > 0 then Hidden := Hidden + [Tag];
    end;
    FState.Scenes[I].HiddenTags := Hidden;
  end;
end;

function TSketchModel.AddTagFolder(const Name: string; Around: Integer): Integer;
begin
  SetLength(FState.TagFolders, TagFolderCount + 1);
  Result := TagFolderCount;
  FState.TagFolders[Result - 1] := Default(TSketchTagFolder);
  FState.TagFolders[Result - 1].Name := Name;
  FState.TagFolders[Result - 1].Folder := Around;
end;

procedure TSketchModel.ChangeTagFolder(Index: Integer; const Folder: TSketchTagFolder);
var
  Around: Integer;
begin
  Around := Folder.Folder;
  while Around > 0 do
  begin
    if Around = Index then
      raise ESketchError.Create('A folder cannot be in itself.');
    Around := FState.TagFolders[Around - 1].Folder;
  end;
  FState.TagFolders[Index - 1] := Folder;
  ChangeContents(Default(TContentChange));
end;

procedure TSketchModel.RemoveTagFolder(Index: Integer);
var
  Numbers: TIndexes;
  Hidden: TArray<Integer>;
  Around, I, J: Integer;

  function Moved(Folder: Integer): Integer;
  begin
    if Folder = Index then Folder := Around;
    Result := Numbers[Folder];
  end;

begin
  Around := FState.TagFolders[Index - 1].Folder;
  Numbers := Without(TagFolderCount, Index);
  for I := 0 to TagCount - 1 do
    FState.Tags[I].Folder := Moved(FState.Tags[I].Folder);
  for I := 0 to TagFolderCount - 1 do
    FState.TagFolders[I].Folder := Moved(FState.TagFolders[I].Folder);
  System.Delete(FState.TagFolders, Index - 1, 1);
  for I := 0 to High(FState.Scenes) do
  begin
    Hidden := nil;
    for J := 0 to High(FState.Scenes[I].HiddenFolders) do
      if FState.Scenes[I].HiddenFolders[J] <> Index then
        Hidden := Hidden + [Numbers[FState.Scenes[I].HiddenFolders[J]]];
    FState.Scenes[I].HiddenFolders := Hidden;
  end;
  ChangeContents(Default(TContentChange));
end;

procedure TSketchModel.CloseTagFolder(Index: Integer; Closed: Boolean);
begin
  if FState.TagFolders[Index - 1].Closed = Closed then Exit;
  FState.TagFolders := System.Copy(FState.TagFolders);
  FState.TagFolders[Index - 1].Closed := Closed;
  Inc(FRevision);
end;

{ How it is shown }

procedure TSketchModel.ViewChanged;
var
  I: Integer;
begin
  Inc(FLastChange);
  FState.Change := FLastChange;
  for I := 0 to High(FUndo) do
  begin
    Inc(FLastChange);
    FUndo[I].Change := FLastChange;
  end;
  for I := 0 to High(FRedo) do
  begin
    Inc(FLastChange);
    FRedo[I].Change := FLastChange;
  end;
end;

procedure TSketchModel.SetStyle(const Value: TSketchStyle);
begin
  if SameStyle(Value, FState.View.Style) then Exit;
  FState.View.Style := Value;
  ViewChanged;
end;

procedure TSketchModel.SetShadows(const Value: TSketchShadows);
begin
  if SameShadows(Value, FState.View.Shadows) then Exit;
  FState.View.Shadows := Value;
  ViewChanged;
end;

function SquarePlace(const Place: TPlace3): TPlace3;
begin
  Result.Origin := Place.Origin;
  Result.X := Normalize3(Place.X);
  Result.Z := Cross3(Result.X, Place.Y);
  if (Length3(Result.X) < 0.5) or (Length3(Result.Z) < 1e-9 * Length3(Place.Y)) or
    (Length3(Place.Y) = 0) then
  begin
    Result := NoPlace3;
    Result.Origin := Place.Origin;
    Exit;
  end;
  Result.Z := Normalize3(Result.Z);
  Result.Y := Cross3(Result.Z, Result.X);
end;

function TSketchModel.GetAxes: TPlace3;
begin
  if FState.Open <> nil then
    Result := SquarePlace(FState.Open[High(FState.Open)].World)
  else if Length3(FState.Axes.X) > 0 then
    Result := FState.Axes
  else
    Result := NoPlace3;
end;

procedure TSketchModel.SetAxes(const Value: TPlace3);
begin
  if FState.Open = nil then FState.Axes := SquarePlace(Value);
end;

procedure TSketchModel.SetTour(const Value: TTourStyle);
begin
  with FState.Tour do
    if (Moves = Value.Moves) and (Loops = Value.Loops) and (MoveTime = Value.MoveTime) and
      (StayTime = Value.StayTime) then Exit;
  FState.Tour := Value;
  FState.Tour.MoveTime := EnsureRange(Value.MoveTime, 0, MostTourTime);
  FState.Tour.StayTime := EnsureRange(Value.StayTime, 0, MostTourTime);
  ViewChanged;
end;

procedure TSketchModel.SetAbout(const Value: TSketchAbout);
begin
  if (Value.Title = FState.About.Title) and (Value.Text = FState.About.Text) then Exit;
  FState.About := Value;
  ViewChanged;
end;

procedure TSketchModel.SetNoFigure(Value: Boolean);
begin
  if Value = FState.NoFigure then Exit;
  FState.NoFigure := Value;
  ViewChanged;
end;

procedure TSketchModel.SetUnits(const Value: TSketchUnits);
begin
  if SameUnits(Value, FState.Units) then Exit;
  FState.Units := Value;
  ViewChanged;
  { What tells lengths looks at it. }
  Inc(FRevision);
end;

procedure TSketchModel.SetCamera(const Value: TSketchCamera);
begin
  FState.View.Camera := Value;
end;

function TSketchModel.GetScene(Index: Integer): TSketchScene;
begin
  Result := FState.Scenes[Index - 1];
end;

function TSketchModel.SceneCount: Integer;
begin
  Result := Length(FState.Scenes);
end;

function TSketchModel.TakeScene(const Name: string;
  const Camera: TSketchCamera): TSketchScene;
var
  I: Integer;
begin
  Result := Default(TSketchScene);
  Result.Name := Name;
  Result.View := FState.View;
  Result.View.Camera := Camera;
  Result.Hides := True;
  Result.HasAxes := True;
  Result.Axes := FState.Axes;
  for I := 1 to TagCount do
    if FState.Tags[I - 1].Hidden then Result.HiddenTags := Result.HiddenTags + [I];
  for I := 1 to TagFolderCount do
    if FState.TagFolders[I - 1].Hidden then
      Result.HiddenFolders := Result.HiddenFolders + [I];
end;

procedure TSketchModel.AddScene(Index: Integer; const Scene: TSketchScene);
begin
  System.Insert(Scene, FState.Scenes, Index - 1);
  NumberScene(Index);
end;

procedure TSketchModel.ChangeScene(Index: Integer; const Scene: TSketchScene);
begin
  FState.Scenes[Index - 1] := Scene;
  NumberScene(Index);
end;

procedure TSketchModel.UpdateScene(Index: Integer; const Camera: TSketchCamera);
var
  Scene: TSketchScene;
begin
  Scene := TakeScene(FState.Scenes[Index - 1].Name, Camera);
  Scene.Tour := FState.Scenes[Index - 1].Tour;
  Scene.Leaves := FState.Scenes[Index - 1].Leaves;
  Scene.Match := FState.Scenes[Index - 1].Match;
  FState.Scenes := System.Copy(FState.Scenes);
  ChangeScene(Index, Scene);
end;

procedure TSketchModel.NumberScene(Index: Integer);
begin
  if FState.Scenes[Index - 1].Number > 0 then Exit;
  Inc(FState.LastScene);
  FState.Scenes[Index - 1].Number := FState.LastScene;
  if FState.Scenes[Index - 1].Hides then UseHiding(FState.LastScene, True);
end;

procedure TSketchModel.UseHiding(Scene: Integer; Store: Boolean);

  { Whether something has to change }
  function Differs(Hidden: Boolean; const HiddenIn: TArray<Integer>): Boolean;
  var
    I: Integer;
  begin
    for I := 0 to High(HiddenIn) do
      if HiddenIn[I] = Scene then Exit(not Hidden);
    Result := Hidden;
  end;

  procedure Change(var Hidden, Selected: Boolean; var HiddenIn: TArray<Integer>);
  var
    Rest: TArray<Integer>;
    I: Integer;
  begin
    if not Store then
    begin
      Hidden := not Hidden;
      Selected := Selected and not Hidden;
      Exit;
    end;
    Rest := nil;
    for I := 0 to High(HiddenIn) do
      if HiddenIn[I] <> Scene then Rest := Rest + [HiddenIn[I]];
    if Hidden then Rest := Rest + [Scene];
    HiddenIn := Rest;
  end;

  { The arrays can be those of a state for Undo, and are copied before they change. }
  function Use(var Content: TSketchContent): Boolean;
  var
    I: Integer;
    Copied: Boolean;
  begin
    Result := False;
    Copied := False;
    for I := 0 to High(Content.Places) do
      with Content.Places[I] do
        if Differs(Hidden, HiddenIn) then
        begin
          if not Copied then Content.Places := System.Copy(Content.Places);
          Copied := True;
          Change(Content.Places[I].Hidden, Content.Places[I].Selected,
            Content.Places[I].HiddenIn);
        end;
    Result := Copied;
    Copied := False;
    for I := 0 to High(Content.Guides) do
      with Content.Guides[I] do
        if Differs(Hidden, HiddenIn) then
        begin
          if not Copied then Content.Guides := System.Copy(Content.Guides);
          Copied := True;
          Change(Content.Guides[I].Hidden, Content.Guides[I].Selected,
            Content.Guides[I].HiddenIn);
        end;
    Result := Result or Copied;
    Copied := False;
    for I := 0 to High(Content.Sizes) do
      with Content.Sizes[I] do
        if Differs(Hidden, HiddenIn) then
        begin
          if not Copied then Content.Sizes := System.Copy(Content.Sizes);
          Copied := True;
          Change(Content.Sizes[I].Hidden, Content.Sizes[I].Selected,
            Content.Sizes[I].HiddenIn);
        end;
    Result := Result or Copied;
    Copied := False;
    for I := 0 to High(Content.Sections) do
      with Content.Sections[I] do
        if Differs(Hidden, HiddenIn) then
        begin
          if not Copied then Content.Sections := System.Copy(Content.Sections);
          Copied := True;
          Change(Content.Sections[I].Hidden, Content.Sections[I].Selected,
            Content.Sections[I].HiddenIn);
        end;
    Result := Result or Copied;
    Copied := False;
    for I := 0 to High(Content.Edges) do
      with Content.Edges[I] do
        if not Dead and Differs(Hidden, HiddenIn) then
        begin
          if not Copied then Content.Edges := System.Copy(Content.Edges);
          Copied := True;
          Change(Content.Edges[I].Hidden, Content.Edges[I].Selected,
            Content.Edges[I].HiddenIn);
        end;
    Result := Result or Copied;
    Copied := False;
    for I := 0 to High(Content.Faces) do
      with Content.Faces[I] do
        if not Dead and Differs(Hidden, HiddenIn) then
        begin
          if not Copied then Content.Faces := System.Copy(Content.Faces);
          Copied := True;
          Change(Content.Faces[I].Hidden, Content.Faces[I].Selected,
            Content.Faces[I].HiddenIn);
        end;
    Result := Result or Copied;
  end;

var
  Content: TSketchContent;
  I: Integer;
begin
  Content := ContentOf(FState);
  if Use(Content) then
  begin
    FState.Edges := Content.Edges;
    FState.Faces := Content.Faces;
    FState.Places := Content.Places;
    FState.Guides := Content.Guides;
    FState.Sizes := Content.Sizes;
    FState.Sections := Content.Sections;
  end;
  for I := 0 to OpenCount - 1 do
    Use(FState.Open[I].Outer);
  for I := 0 to PartCount - 1 do
    if Use(FState.Parts[I].Content) and not Store then
    begin
      Inc(FLastChange);
      FState.Parts[I].Version := FLastChange;
    end;
  FBoxParts := nil;
end;

procedure TSketchModel.RemoveScene(Index: Integer);
begin
  System.Delete(FState.Scenes, Index - 1, 1);
end;

procedure TSketchModel.ShowTags(const Hidden: array of Integer);
var
  Folders: TArray<Integer>;
  I: Integer;
begin
  Folders := nil;
  for I := 1 to TagFolderCount do
    if FState.TagFolders[I - 1].Hidden then Folders := Folders + [I];
  ShowTags(Hidden, Folders);
end;

procedure TSketchModel.ShowTags(const Hidden, HiddenFolders: array of Integer);

  function Has(const List: array of Integer; Number: Integer): Boolean;
  var
    I: Integer;
  begin
    for I := 0 to High(List) do
      if List[I] = Number then Exit(True);
    Result := False;
  end;

var
  Tags: TSketchTags;
  Folders: TSketchTagFolders;
  I: Integer;
  Any: Boolean;
begin
  if FChanging then
    raise ESketchError.Create('The model is being changed.');
  Any := False;
  { The arrays can be those of a state for Undo. }
  Tags := System.Copy(FState.Tags);
  for I := 0 to High(Tags) do
  begin
    Tags[I].Hidden := Has(Hidden, I + 1);
    Any := Any or (Tags[I].Hidden <> FState.Tags[I].Hidden);
  end;
  Folders := System.Copy(FState.TagFolders);
  for I := 0 to High(Folders) do
  begin
    Folders[I].Hidden := Has(HiddenFolders, I + 1);
    Any := Any or (Folders[I].Hidden <> FState.TagFolders[I].Hidden);
  end;
  if not Any then Exit;
  FState.Tags := Tags;
  FState.TagFolders := Folders;
  ChangeContents(Default(TContentChange));
  Inc(FRevision);
end;

procedure TSketchModel.ShowScene(Index: Integer);
var
  Parts: TSceneParts;
begin
  Parts := SceneParts(Index);
  if spStyle in Parts then
    FState.View.Style := FState.Scenes[Index - 1].View.Style;
  if spShadows in Parts then
    FState.View.Shadows := FState.Scenes[Index - 1].View.Shadows;
  if spSections in Parts then
    FState.View.Cutting := FState.Scenes[Index - 1].View.Cutting;
  if spHiding in Parts then
    UseHiding(FState.Scenes[Index - 1].Number, False);
  if spAxes in Parts then
    FState.Axes := FState.Scenes[Index - 1].Axes;
  Inc(FRevision);
  if spTags in Parts then
    ShowTags(FState.Scenes[Index - 1].HiddenTags, FState.Scenes[Index - 1].HiddenFolders);
end;

function TSketchModel.SceneParts(Index: Integer): TSceneParts;
begin
  Result := [Low(TScenePart)..High(TScenePart)] - FState.Scenes[Index - 1].Leaves;
  if not FState.Scenes[Index - 1].Hides then Exclude(Result, spHiding);
  if not FState.Scenes[Index - 1].HasAxes then Exclude(Result, spAxes);
  if not FState.Scenes[Index - 1].View.Camera.Known then Exclude(Result, spCamera);
end;

procedure TSketchModel.SetSceneTour(Index: Integer; const Value: TSceneTour);
begin
  { They can be those of a state for Undo. }
  FState.Scenes := System.Copy(FState.Scenes);
  with FState.Scenes[Index - 1] do
  begin
    Tour := Value;
    Tour.MoveTime := EnsureRange(Value.MoveTime, 0, MostTourTime);
    Tour.StayTime := EnsureRange(Value.StayTime, 0, MostTourTime);
  end;
end;

procedure TSketchModel.SetSceneParts(Index: Integer; Parts: TSceneParts;
  const Camera: TSketchCamera);
begin
  { They can be those of a state for Undo. }
  FState.Scenes := System.Copy(FState.Scenes);
  with FState.Scenes[Index - 1] do
  begin
    Leaves := [Low(TScenePart)..High(TScenePart)] - Parts;
    if (spCamera in Parts) and not View.Camera.Known then
      View.Camera := Camera;
    if (spHiding in Parts) and not Hides then
    begin
      Hides := True;
      UseHiding(Number, True);
    end;
    if (spAxes in Parts) and not HasAxes then
    begin
      HasAxes := True;
      Axes := FState.Axes;
    end;
  end;
end;

procedure TSketchModel.ShadeSelected(Casts, Receives: TShadeChange);

  procedure Change(var Flag: Boolean; Kind: TShadeChange);
  begin
    if Kind <> scKeep then Flag := Kind = scOff;
  end;

var
  I: Integer;
begin
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then
    begin
      Change(FState.Faces[I].Paint.NoCast, Casts);
      Change(FState.Faces[I].Paint.NoReceive, Receives);
    end;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Locked then
    begin
      Change(FState.Places[I].NoCast, Casts);
      Change(FState.Places[I].NoReceive, Receives);
    end;
end;

procedure TSketchModel.TagSelected(Tag: Integer);
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected then FState.Edges[I].Tag := Tag;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then FState.Faces[I].Paint.Tag := Tag;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Locked then
      FState.Places[I].Tag := Tag;
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected then FState.Guides[I].Tag := Tag;
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected then FState.Sizes[I].Tag := Tag;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected then FState.Sections[I].Tag := Tag;
  ChangeContents(Default(TContentChange));
end;

procedure TSketchModel.ReplaceTag(Old, Tag: Integer);
var
  Change: TContentChange;
  I: Integer;
begin
  if Old = Tag then Exit;
  if Old > 0 then
  begin
    Change := Default(TContentChange);
    SetLength(Change.Tags, Length(FState.Tags) + 1);
    for I := 0 to High(Change.Tags) do
      Change.Tags[I] := I;
    Change.Tags[Old] := Tag;
    ChangeContents(Change);
    Exit;
  end;
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Tag = 0 then FState.Edges[I].Tag := Tag;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Paint.Tag = 0 then FState.Faces[I].Paint.Tag := Tag;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Tag = 0 then FState.Places[I].Tag := Tag;
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Tag = 0 then FState.Guides[I].Tag := Tag;
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Tag = 0 then FState.Sizes[I].Tag := Tag;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Tag = 0 then FState.Sections[I].Tag := Tag;
  ChangeContents(Default(TContentChange));
end;

procedure TSketchModel.TagPlacesOf(Part, Tag: Integer);

  procedure Look(var Places: TSketchPlaces);
  var
    I: Integer;
    Found: Boolean;
  begin
    Found := False;
    for I := 0 to High(Places) do
      Found := Found or (Places[I].Part = Part) and (Places[I].Tag <> Tag);
    if not Found then Exit;
    { States for Undo can have the same list. }
    Places := System.Copy(Places);
    for I := 0 to High(Places) do
      if Places[I].Part = Part then Places[I].Tag := Tag;
  end;

var
  I: Integer;
begin
  Look(FState.Places);
  FState.Parts := System.Copy(FState.Parts);
  for I := 0 to High(FState.Parts) do
    Look(FState.Parts[I].Content.Places);
  FState.Open := System.Copy(FState.Open);
  for I := 0 to High(FState.Open) do
    Look(FState.Open[I].Outer.Places);
  ChangeContents(Default(TContentChange));
end;

procedure TSketchModel.HideSelected;
var
  Left: TIndexes;
  I: Integer;
begin
  Left := nil;
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected then FState.Edges[I].Hidden := True;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then FState.Faces[I].Hidden := True;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected then
      if FState.Places[I].Locked then
        Append(Left, I)
      else
        FState.Places[I].Hidden := True;
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected then FState.Guides[I].Hidden := True;
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected then FState.Sizes[I].Hidden := True;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected then FState.Sections[I].Hidden := True;
  { What is locked stays, and one can still unlock it. }
  SelectNone;
  for I := 0 to High(Left) do
    FState.Places[Left[I]].Selected := True;
end;

procedure TSketchModel.ShowSelected;
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected then FState.Edges[I].Hidden := False;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then FState.Faces[I].Hidden := False;
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected then FState.Places[I].Hidden := False;
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected then FState.Guides[I].Hidden := False;
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected then FState.Sizes[I].Hidden := False;
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected then FState.Sections[I].Hidden := False;
end;

procedure TSketchModel.ShowAll;
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    FState.Edges[I].Hidden := False;
  for I := 0 to FaceCount - 1 do
    FState.Faces[I].Hidden := False;
  for I := 0 to PlaceCount - 1 do
    FState.Places[I].Hidden := False;
  for I := 0 to GuideCount - 1 do
    FState.Guides[I].Hidden := False;
  for I := 0 to SizeCount - 1 do
    FState.Sizes[I].Hidden := False;
  for I := 0 to SectionCount - 1 do
    FState.Sections[I].Hidden := False;
end;

procedure TSketchModel.NamePlace(Index: Integer; const Name: string);
begin
  if FState.Parts[FState.Places[Index].Part].IsGroup then
    FState.Places[Index].Name := Name
  else
    FState.Parts[FState.Places[Index].Part].Name := Name;
end;

{ The selection }

procedure TSketchModel.SelectNone;
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    FState.Edges[I].Selected := False;
  for I := 0 to FaceCount - 1 do
    FState.Faces[I].Selected := False;
  for I := 0 to PlaceCount - 1 do
    FState.Places[I].Selected := False;
  for I := 0 to GuideCount - 1 do
    FState.Guides[I].Selected := False;
  for I := 0 to SizeCount - 1 do
    FState.Sizes[I].Selected := False;
  for I := 0 to SectionCount - 1 do
    FState.Sections[I].Selected := False;
  for I := 0 to DrawingCount - 1 do
    FState.Drawings[I].Selected := False;
  Inc(FRevision);
end;

procedure TSketchModel.SelectAll;
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    FState.Edges[I].Selected := IsSeen(FState.Edges[I].Hidden) and not FState.Edges[I].Off;
  for I := 0 to FaceCount - 1 do
    FState.Faces[I].Selected := IsSeen(FState.Faces[I].Hidden) and
      not FState.Faces[I].Paint.Off;
  for I := 0 to PlaceCount - 1 do
    FState.Places[I].Selected := IsShown(FState.Places[I]);
  for I := 0 to GuideCount - 1 do
    FState.Guides[I].Selected := FState.View.Style.Guides and
      IsSeen(FState.Guides[I].Hidden) and
      not FState.Guides[I].Off;
  for I := 0 to SizeCount - 1 do
    FState.Sizes[I].Selected := IsSeen(FState.Sizes[I].Hidden) and not FState.Sizes[I].Off;
  for I := 0 to SectionCount - 1 do
    FState.Sections[I].Selected := FState.View.Style.Sections and
      not FState.Sections[I].Hidden and not FState.Sections[I].Off;
  Inc(FRevision);
end;

procedure TSketchModel.InvertSelection;
var
  Old: TSketchState;
  I: Integer;
begin
  Old := CopyState(FState);
  SelectAll;
  for I := 0 to High(Old.Edges) do
    if Old.Edges[I].Selected then FState.Edges[I].Selected := False;
  for I := 0 to High(Old.Faces) do
    if Old.Faces[I].Selected then FState.Faces[I].Selected := False;
  for I := 0 to High(Old.Places) do
    if Old.Places[I].Selected then FState.Places[I].Selected := False;
  for I := 0 to High(Old.Guides) do
    if Old.Guides[I].Selected then FState.Guides[I].Selected := False;
  for I := 0 to High(Old.Sizes) do
    if Old.Sizes[I].Selected then FState.Sizes[I].Selected := False;
  for I := 0 to High(Old.Sections) do
    if Old.Sections[I].Selected then FState.Sections[I].Selected := False;
end;

procedure TSketchModel.LockSelected(Value: Boolean);
var
  I: Integer;
begin
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected then FState.Places[I].Locked := Value;
end;

{ What was selected and can be put somewhere else }

function TSketchModel.TakeSelected: TSketchClip;
var
  All: TSketchContent;
  Beside: TIndexLists;
  Places: TIndexes;
  Loops: TLoops;
  I, J, K, N, NumPoints: Integer;
  Mine: Boolean;
  Found: TSketchClip;

  function PlaceOf(Point: Integer): Integer;
  begin
    if Places[Point] < 0 then
    begin
      Places[Point] := NumPoints;
      Found.Content.Points[NumPoints] := All.Points[Point];
      Inc(NumPoints);
    end;
    Result := Places[Point];
  end;

begin
  Found := Default(TSketchClip);
  All := ContentOf(FState);
  Places := nil;
  SetLength(Places, Length(All.Points));
  for I := 0 to High(Places) do
    Places[I] := -1;
  NumPoints := 0;
  SetLength(Found.Content.Points, Length(All.Points));
  Beside := FacesOfEdges(All);
  { Edges and faces are counted at first, as there can be many. }
  for K := 0 to 1 do
  begin
    N := 0;
    for I := 0 to High(All.Edges) do
    begin
      if All.Edges[I].Dead then Continue;
      Mine := All.Edges[I].Selected;
      for J in Beside[I] do
        Mine := Mine or All.Faces[J].Selected;
      if not Mine then Continue;
      if K = 1 then
      begin
        Found.Content.Edges[N] := All.Edges[I];
        Found.Content.Edges[N].A := PlaceOf(All.Edges[I].A);
        Found.Content.Edges[N].B := PlaceOf(All.Edges[I].B);
        Found.Content.Edges[N].Selected := False;
      end;
      Inc(N);
    end;
    if K = 0 then SetLength(Found.Content.Edges, N);
  end;
  for I := 0 to High(All.Faces) do
    if All.Faces[I].Selected and not All.Faces[I].Dead then
    begin
      Loops := nil;
      SetLength(Loops, Length(All.Faces[I].Loops));
      for J := 0 to High(Loops) do
      begin
        SetLength(Loops[J], Length(All.Faces[I].Loops[J]));
        for K := 0 to High(Loops[J]) do
          Loops[J][K] := PlaceOf(All.Faces[I].Loops[J][K]);
      end;
      N := Length(Found.Content.Faces);
      SetLength(Found.Content.Faces, N + 1);
      Found.Content.Faces[N] := All.Faces[I];
      Found.Content.Faces[N].Loops := Loops;
      Found.Content.Faces[N].Selected := False;
    end;
  SetLength(Found.Content.Points, NumPoints);
  for I := 0 to High(All.Places) do
    if All.Places[I].Selected and not All.Places[I].Dead then
      Found.Content.Places := Found.Content.Places + [All.Places[I]];
  for I := 0 to High(All.Guides) do
    if All.Guides[I].Selected and not All.Guides[I].Dead then
      Found.Content.Guides := Found.Content.Guides + [All.Guides[I]];
  for I := 0 to High(All.Sizes) do
    if All.Sizes[I].Selected and not All.Sizes[I].Dead then
      Found.Content.Sizes := Found.Content.Sizes + [All.Sizes[I]];
  for I := 0 to High(All.Sections) do
    if All.Sections[I].Selected and not All.Sections[I].Dead then
      Found.Content.Sections := Found.Content.Sections + [All.Sections[I]];
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected then
      Found.Drawings := Found.Drawings + [FState.Drawings[I]];
  Found.Parts := System.Copy(FState.Parts);
  Found.Materials := System.Copy(FState.Materials);
  Found.Tags := System.Copy(FState.Tags);
  { Its tags do not know their folders. }
  for I := 0 to High(Found.Tags) do
    Found.Tags[I].Hidden := TagIsOff(FState, I + 1);
  Found.Document := FDocument;
  with Found.Content do
    Found.Filled := (Edges <> nil) or (Places <> nil) or (Guides <> nil) or (Sizes <> nil) or
      (Sections <> nil) or (Found.Drawings <> nil);
  if Found.Filled then Found.Spot := SelectionBox.Min;
  Result := Found;
end;

procedure TSketchModel.MirrorSelected(const Origin, Normal: TVector3; Copies: Boolean);
var
  Factors: TVector3;
  Clip: TSketchClip;
begin
  Factors := Vector3(1, 1, 1);
  if Abs(Normal.X) > 0.5 then Factors.X := -1;
  if Abs(Normal.Y) > 0.5 then Factors.Y := -1;
  if Abs(Normal.Z) > 0.5 then Factors.Z := -1;
  if not Copies then
  begin
    ScaleSelected(Origin, Factors);
    Exit;
  end;
  Clip := TakeSelected;
  { Plans are only to be traced. }
  Clip.Drawings := nil;
  Clip.Content := MovedContent(Clip.Content, ChangedPlace(pcScale, Origin, Factors, 0));
  PutClip(Clip, Vector3(0, 0, 0));
end;

type
  { Which numbers a content uses, from 1. Those of parts begin with 0. }
  TUsedNumbers = record
    Parts, Materials, Tags: array of Boolean;
  end;

procedure FindUsed(const Content: TSketchContent; const Parts: TSketchParts;
  var Used: TUsedNumbers);
var
  I: Integer;
begin
  for I := 0 to High(Content.Edges) do
    if not Content.Edges[I].Dead then
    begin
      Used.Materials[Content.Edges[I].Paint] := True;
      Used.Tags[Content.Edges[I].Tag] := True;
    end;
  for I := 0 to High(Content.Faces) do
    if not Content.Faces[I].Dead then
    begin
      Used.Materials[Content.Faces[I].Paint.Front] := True;
      Used.Materials[Content.Faces[I].Paint.Back] := True;
      Used.Tags[Content.Faces[I].Paint.Tag] := True;
    end;
  for I := 0 to High(Content.Guides) do
    Used.Tags[Content.Guides[I].Tag] := True;
  for I := 0 to High(Content.Sizes) do
  begin
    Used.Materials[Content.Sizes[I].Paint] := True;
    Used.Tags[Content.Sizes[I].Tag] := True;
  end;
  for I := 0 to High(Content.Sections) do
    Used.Tags[Content.Sections[I].Tag] := True;
  for I := 0 to High(Content.Places) do
    if not Content.Places[I].Dead then
    begin
      Used.Materials[Content.Places[I].Paint] := True;
      Used.Tags[Content.Places[I].Tag] := True;
      if Used.Parts[Content.Places[I].Part] then Continue;
      Used.Parts[Content.Places[I].Part] := True;
      FindUsed(Parts[Content.Places[I].Part].Content, Parts, Used);
    end;
end;

function NothingUsed(Parts, Materials, Tags: Integer): TUsedNumbers;
begin
  Result := Default(TUsedNumbers);
  SetLength(Result.Parts, Parts);
  SetLength(Result.Materials, Materials + 1);
  SetLength(Result.Tags, Tags + 1);
end;

function TSketchModel.AdoptClip(var Clip: TSketchClip): Boolean;
var
  Used: TUsedNumbers;
  Change: TContentChange;
  Parts: TIndexes;
  IsHere: Boolean;
  Last: Integer;

  { The arrays of a content are only replaced, so the same ones are the same content. }
  function SameContent(const A, B: TSketchContent): Boolean;
  begin
    Result := (Pointer(A.Points) = Pointer(B.Points)) and
      (Pointer(A.Edges) = Pointer(B.Edges)) and (Pointer(A.Faces) = Pointer(B.Faces)) and
      (Pointer(A.Places) = Pointer(B.Places));
  end;

  procedure Renumber(var Content: TSketchContent);
  var
    I: Integer;
  begin
    ChangeContent(Content, Change);
    Content.Places := System.Copy(Content.Places);
    for I := 0 to High(Content.Places) do
    begin
      Content.Places[I].Part := Parts[Content.Places[I].Part];
      { Those are the scenes of the other model. }
      if not IsHere then Content.Places[I].HiddenIn := nil;
    end;
    if IsHere then Exit;
    Content.Edges := System.Copy(Content.Edges);
    for I := 0 to High(Content.Edges) do
      Content.Edges[I].HiddenIn := nil;
    Content.Faces := System.Copy(Content.Faces);
    for I := 0 to High(Content.Faces) do
      Content.Faces[I].HiddenIn := nil;
    Content.Guides := System.Copy(Content.Guides);
    for I := 0 to High(Content.Guides) do
      Content.Guides[I].HiddenIn := nil;
    Content.Sizes := System.Copy(Content.Sizes);
    for I := 0 to High(Content.Sizes) do
      Content.Sizes[I].HiddenIn := nil;
    Content.Sections := System.Copy(Content.Sections);
    for I := 0 to High(Content.Sections) do
      Content.Sections[I].HiddenIn := nil;
  end;

  function PartNamed(const Name: string): Integer;
  begin
    for Result := 0 to PartCount - 1 do
      if not FState.Parts[Result].IsGroup and (FState.Parts[Result].Name = Name) then Exit;
    Result := -1;
  end;

  procedure AdoptPart(Index: Integer);
  var
    Part: TSketchPart;
    I, N: Integer;
  begin
    if Parts[Index] >= 0 then Exit;
    Part := Clip.Parts[Index];
    for I := 0 to PartCount - 1 do
      if SameContent(FState.Parts[I].Content, Part.Content) and
        (FState.Parts[I].Name = Part.Name) and (FState.Parts[I].IsGroup = Part.IsGroup) and
        ((Part.Content.Points <> nil) or (Part.Content.Places <> nil)) then
      begin
        Parts[Index] := I;
        Exit;
      end;
    { What was changed since then is put in as it is now. }
    if IsHere and not Part.IsGroup then Parts[Index] := PartNamed(Part.Name);
    if Parts[Index] >= 0 then Exit;
    for I := 0 to High(Part.Content.Places) do
      if not Part.Content.Places[I].Dead then AdoptPart(Part.Content.Places[I].Part);
    Renumber(Part.Content);
    Part.Content.Edges := System.Copy(Part.Content.Edges);
    for I := 0 to High(Part.Content.Edges) do
      if Part.Content.Edges[I].Curve <> 0 then
      begin
        Last := Max(Last, Abs(Part.Content.Edges[I].Curve));
        Inc(Part.Content.Edges[I].Curve, Sign(Part.Content.Edges[I].Curve) *
          FState.LastCurve);
      end;
    Part.Content.Sections := System.Copy(Part.Content.Sections);
    for I := 0 to High(Part.Content.Sections) do
      Part.Content.Sections[I].Number := NewSectionNumber;
    N := 1;
    if not Part.IsGroup then
      while PartNamed(Part.Name) >= 0 do
      begin
        Part.Name := Format('%s #%d', [Clip.Parts[Index].Name, N]);
        Inc(N);
      end;
    Inc(FLastChange);
    Part.Version := FLastChange;
    SetLength(FState.Parts, PartCount + 1);
    FState.Parts[PartCount - 1] := Part;
    Parts[Index] := PartCount - 1;
    FBoxParts := nil;
  end;

  function Holds(Part, Inner: Integer): Boolean;
  var
    I: Integer;
  begin
    Result := Part = Inner;
    for I := 0 to High(FState.Parts[Part].Content.Places) do
      if not Result and not FState.Parts[Part].Content.Places[I].Dead then
        Result := Holds(FState.Parts[Part].Content.Places[I].Part, Inner);
  end;

var
  I, J: Integer;
begin
  Result := Clip.Filled;
  if not Result then Exit;
  IsHere := Clip.Document = FDocument;
  Used := NothingUsed(Length(Clip.Parts), Length(Clip.Materials), Length(Clip.Tags));
  FindUsed(Clip.Content, Clip.Parts, Used);
  Change := Default(TContentChange);
  SetLength(Change.Materials, Length(Clip.Materials) + 1);
  for I := 1 to High(Change.Materials) do
  begin
    if not Used.Materials[I] then Continue;
    Change.Materials[I] := FindSame(Clip.Materials[I - 1]);
    if (Change.Materials[I] = 0) and IsHere then
      Change.Materials[I] := FindMaterial(Clip.Materials[I - 1].Name);
    if Change.Materials[I] = 0 then
      Change.Materials[I] := AddMaterial(Clip.Materials[I - 1]);
  end;
  SetLength(Change.Tags, Length(Clip.Tags) + 1);
  for I := 1 to High(Change.Tags) do
  begin
    if not Used.Tags[I] then Continue;
    for J := 1 to TagCount do
      if FState.Tags[J - 1].Name = Clip.Tags[I - 1].Name then Change.Tags[I] := J;
    if Change.Tags[I] > 0 then Continue;
    Change.Tags[I] := AddTag(Clip.Tags[I - 1].Name);
    FState.Tags[Change.Tags[I] - 1].Color := Clip.Tags[I - 1].Color;
    FState.Tags[Change.Tags[I] - 1].Pattern := Clip.Tags[I - 1].Pattern;
    FState.Tags[Change.Tags[I] - 1].Hidden := Clip.Tags[I - 1].Hidden;
  end;
  Parts := nil;
  SetLength(Parts, Length(Clip.Parts));
  for I := 0 to High(Parts) do
    Parts[I] := -1;
  Last := 0;
  for I := 0 to High(Clip.Content.Places) do
    AdoptPart(Clip.Content.Places[I].Part);
  Inc(FState.LastCurve, Last);
  { No part can be put into itself. }
  for I := 0 to High(Clip.Content.Places) do
    for J := 0 to OpenCount - 1 do
      if Holds(Parts[Clip.Content.Places[I].Part],
        FState.Open[J].Outer.Places[FState.Open[J].Index].Part) then Exit(False);
  Renumber(Clip.Content);
  Clip.Parts := System.Copy(FState.Parts);
  Clip.Materials := System.Copy(FState.Materials);
  Clip.Tags := System.Copy(FState.Tags);
  Clip.Document := FDocument;
end;

procedure TSketchModel.PutClip(const Clip: TSketchClip; const Way: TVector3);
var
  I: Integer;
begin
  SelectNone;
  for I := 0 to High(Clip.Drawings) do
  begin
    AddDrawing(Clip.Drawings[I]);
    ChangePoint(FState.Drawings[DrawingCount - 1].Origin, pcMove, Way, Way, 0);
  end;
  Put(Clip.Content, Way, False);
end;

procedure TSketchModel.Purge(out NumParts, NumMaterials, NumTags: Integer);
var
  Used: TUsedNumbers;
  Change: TContentChange;
  Parts: TIndexes;
  I, J, N: Integer;
  Hidden: TArray<Integer>;

  procedure Renumber(var Places: TSketchPlaces);
  var
    K: Integer;
  begin
    Places := System.Copy(Places);
    for K := 0 to High(Places) do
      if not Places[K].Dead then Places[K].Part := Parts[Places[K].Part];
  end;

begin
  Used := NothingUsed(PartCount, MaterialCount, TagCount);
  FindUsed(ContentOf(FState), FState.Parts, Used);
  for I := 0 to OpenCount - 1 do
    FindUsed(FState.Open[I].Outer, FState.Parts, Used);
  N := 0;
  Parts := nil;
  SetLength(Parts, PartCount);
  for I := 0 to High(Parts) do
  begin
    if not Used.Parts[I] then Continue;
    Parts[I] := N;
    FState.Parts[N] := FState.Parts[I];
    Inc(N);
  end;
  NumParts := PartCount - N;
  if NumParts > 0 then
  begin
    SetLength(FState.Parts, N);
    Renumber(FState.Places);
    for I := 0 to OpenCount - 1 do
      Renumber(FState.Open[I].Outer.Places);
    for I := 0 to PartCount - 1 do
      Renumber(FState.Parts[I].Content.Places);
    FBoxParts := nil;
  end;
  Change := Default(TContentChange);
  SetLength(Change.Materials, MaterialCount + 1);
  N := 0;
  for I := 1 to MaterialCount do
    if Used.Materials[I] then
    begin
      Inc(N);
      Change.Materials[I] := N;
      FState.Materials[N - 1] := FState.Materials[I - 1];
    end;
  NumMaterials := MaterialCount - N;
  SetLength(FState.Materials, N);
  SetLength(Change.Tags, TagCount + 1);
  N := 0;
  for I := 1 to TagCount do
    if Used.Tags[I] then
    begin
      Inc(N);
      Change.Tags[I] := N;
      FState.Tags[N - 1] := FState.Tags[I - 1];
    end;
  NumTags := TagCount - N;
  SetLength(FState.Tags, N);
  if NumMaterials + NumTags = 0 then Exit;
  ChangeContents(Change);
  FState.Scenes := System.Copy(FState.Scenes);
  for I := 0 to High(FState.Scenes) do
  begin
    Hidden := nil;
    for J in FState.Scenes[I].HiddenTags do
      if Change.Tags[J] > 0 then Hidden := Hidden + [Change.Tags[J]];
    FState.Scenes[I].HiddenTags := Hidden;
  end;
end;

procedure TSketchModel.SelectPlace(Index: Integer; Value: Boolean);
begin
  FState.Places[Index].Selected := Value;
  Inc(FRevision);
end;

procedure TSketchModel.SelectEdge(Edge: Integer; Value: Boolean);
var
  I: Integer;
begin
  FState.Edges[Edge].Selected := Value;
  if FState.Edges[Edge].Curve <> 0 then
    for I := 0 to EdgeCount - 1 do
      if FState.Edges[I].Curve = FState.Edges[Edge].Curve then
        FState.Edges[I].Selected := Value;
  Inc(FRevision);
end;

procedure TSketchModel.SelectFace(Face: Integer; Value: Boolean);
begin
  FState.Faces[Face].Selected := Value;
  Inc(FRevision);
end;

procedure TSketchModel.SelectSurface(Face: Integer; Value: Boolean);
var
  Surface: TIndexes;
  I: Integer;
begin
  Surface := SurfaceOf(Face);
  for I := 0 to High(Surface) do
    FState.Faces[Surface[I]].Selected := Value;
  Inc(FRevision);
end;

procedure TSketchModel.SelectConnected;
var
  Marks: TMarks;
  I, J, Found: Integer;
  Again: Boolean;
begin
  MarkPoints(SelectedPoints, PointCount, Marks);
  repeat
    Again := False;
    for I := 0 to EdgeCount - 1 do
      if Marks[FState.Edges[I].A] <> Marks[FState.Edges[I].B] then
      begin
        Marks[FState.Edges[I].A] := True;
        Marks[FState.Edges[I].B] := True;
        Again := True;
      end;
    { A hole is only connected through the face that it is in. }
    for I := 0 to FaceCount - 1 do
    begin
      Found := 0;
      for J := 0 to High(FState.Faces[I].Loops) do
        if Marks[FState.Faces[I].Loops[J][0]] then Inc(Found);
      if (Found = 0) or (Found = Length(FState.Faces[I].Loops)) then Continue;
      for J := 0 to High(FState.Faces[I].Loops) do
        Marks[FState.Faces[I].Loops[J][0]] := True;
      Again := True;
    end;
  until not Again;
  for I := 0 to EdgeCount - 1 do
    if Marks[FState.Edges[I].A] and not FState.Edges[I].Hidden and not FState.Edges[I].Off then
      FState.Edges[I].Selected := True;
  for I := 0 to FaceCount - 1 do
    if Marks[FState.Faces[I].Loops[0][0]] and not FState.Faces[I].Hidden and
      not FState.Faces[I].Paint.Off then
      FState.Faces[I].Selected := True;
  Inc(FRevision);
end;

function TSketchModel.HasSelection: Boolean;
var
  I: Integer;
begin
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected then Exit(True);
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then Exit(True);
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected then Exit(True);
  for I := 0 to GuideCount - 1 do
    if FState.Guides[I].Selected then Exit(True);
  for I := 0 to SizeCount - 1 do
    if FState.Sizes[I].Selected then Exit(True);
  for I := 0 to SectionCount - 1 do
    if FState.Sections[I].Selected then Exit(True);
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected then Exit(True);
  Result := False;
end;

function TSketchModel.SelectionBox: TBox3;
var
  Points: TIndexes;
  I: Integer;
begin
  Result.Clear;
  Points := SelectedPoints;
  for I := 0 to High(Points) do
    Result.Include(FState.Points[Points[I]]);
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Dead then
      IncludeBox(Result, PlacedBox(I));
  for I := 0 to DrawingCount - 1 do
    if FState.Drawings[I].Selected then
      IncludeDrawing(Result, FState.Drawings[I]);
end;

{ Soft edges }

{ Changes the edges between the faces of a content, all of them or what is selected. False when
  they are like that already. }
function SoftenContent(var Content: TSketchContent; All: Boolean;
  const Softening: TSoftening): Boolean;
const
  { In degrees, between faces that count as one plane }
  FlatAngle = 0.05;
var
  Beside: TIndexLists;
  Fresh: TSketchEdges;
  I, Turn: Integer;
  Other: TVector3;
  Angle: Double;
  Soft, Smooth: Boolean;

  { 1 when the outline goes from A to B, and else -1 }
  function WayAlong(const Face: TSketchFace; A, B: Integer): Integer;
  var
    J, K, P: Integer;
  begin
    for J := 0 to High(Face.Loops) do
    begin
      P := Face.Loops[J][High(Face.Loops[J])];
      for K := 0 to High(Face.Loops[J]) do
      begin
        if (P = A) and (Face.Loops[J][K] = B) then Exit(1);
        P := Face.Loops[J][K];
      end;
    end;
    Result := -1;
  end;

begin
  Beside := FacesOfEdges(Content);
  Fresh := nil;
  for I := 0 to High(Content.Edges) do
  begin
    if Content.Edges[I].Dead then Continue;
    if not (All or Content.Edges[I].Selected or (Length(Beside[I]) = 2) and
      Content.Faces[Beside[I][0]].Selected and Content.Faces[Beside[I][1]].Selected) then
      Continue;
    Soft := False;
    if Length(Beside[I]) = 2 then
    begin
      Other := Content.Faces[Beside[I][1]].Normal;
      { Faces that look to the same side go along the edge in different directions. }
      Turn := WayAlong(Content.Faces[Beside[I][0]], Content.Edges[I].A, Content.Edges[I].B) *
        WayAlong(Content.Faces[Beside[I][1]], Content.Edges[I].A, Content.Edges[I].B);
      Other := Scale3(Other, -Turn);
      with Content.Faces[Beside[I][0]] do
        Angle := RadToDeg(ArcTan2(Length3(Cross3(Normal, Other)), Dot3(Normal, Other)));
      Soft := (Softening.Angle > 0) and (Angle <= Softening.Angle + 1e-6) and
        (Softening.Flat or (Angle > FlatAngle));
    end
    { The end of a surface is no edge between two faces. }
    else if Softening.Angle > 0 then
      Continue;
    Smooth := Soft and Softening.Smooth;
    if (Content.Edges[I].Soft = Soft) and (Content.Edges[I].Smooth = Smooth) then Continue;
    if Fresh = nil then Fresh := System.Copy(Content.Edges);
    Fresh[I].Soft := Soft;
    Fresh[I].Smooth := Smooth;
  end;
  Result := Fresh <> nil;
  { States for Undo can have the same list. }
  if Result then Content.Edges := Fresh;
end;

procedure TSketchModel.TouchPart(Part: Integer);
begin
  FState.Parts[Part].Letters := '';
  FState.Parts[Part].Copies := '';
  Inc(FLastChange);
  FState.Parts[Part].Version := FLastChange;
  FBoxParts := nil;
end;

{ Places is a list that nothing else has. Again tells that the group around them has become one
  of its own, so that the groups in it have to, too. }
function TSketchModel.SoftenPlaces(var Places: TSketchPlaces; Within, Again: Boolean;
  var Done: TArray<Boolean>; const Softening: TSoftening): Boolean;
var
  { The new part instead of a group that is at other places, too }
  Owns: TIndexes;
  I, J, Part, Number: Integer;
  Content: TSketchContent;
  IsNew: Boolean;

  function IsMine(Index: Integer): Boolean;
  begin
    Result := not Places[Index].Dead and not Places[Index].Locked and
      IsShown(Places[Index]) and (Within or Places[Index].Selected);
  end;

begin
  Result := False;
  Owns := nil;
  SetLength(Owns, PartCount);
  for I := 0 to High(Owns) do
    Owns[I] := -1;
  for I := 0 to High(Places) do
  begin
    if not IsMine(I) then Continue;
    Part := Places[I].Part;
    if (Part < Length(Owns)) and (Owns[Part] >= 0) then
    begin
      Places[I].Part := Owns[Part];
      Result := True;
      Continue;
    end;
    if Done[Part] then Continue;
    if FState.Parts[Part].IsGroup then
    begin
      Number := 0;
      for J := 0 to High(Places) do
        if IsMine(J) and (Places[J].Part = Part) then Inc(Number);
      if Again or (CountPlaces(Part) > Number) then
      begin
        SetLength(FState.Parts, PartCount + 1);
        FState.Parts[PartCount - 1] := FState.Parts[Part];
        SetLength(Done, PartCount);
        Owns[Part] := PartCount - 1;
        Part := PartCount - 1;
        Places[I].Part := Part;
        Result := True;
        FBoxParts := nil;
      end;
    end;
    Done[Part] := True;
    Content := FState.Parts[Part].Content;
    IsNew := SoftenContent(Content, True, Softening);
    if Content.Places <> nil then
    begin
      Content.Places := System.Copy(Content.Places);
      if SoftenPlaces(Content.Places, True, Part >= Length(Owns), Done, Softening) then
        IsNew := True;
    end;
    if not IsNew then Continue;
    FState.Parts[Part].Content := Content;
    TouchPart(Part);
    Result := True;
  end;
end;

function TSketchModel.SoftenSelected(const Softening: TSoftening): Boolean;
var
  Content: TSketchContent;
  Done: TArray<Boolean>;
begin
  Content := ContentOf(FState);
  Result := SoftenContent(Content, False, Softening);
  if Result then FState.Edges := Content.Edges;
  Done := nil;
  SetLength(Done, PartCount);
  FState.Parts := System.Copy(FState.Parts);
  if SoftenPlaces(FState.Places, False, False, Done, Softening) then Result := True;
end;

function TSketchModel.CanSoften: Boolean;
var
  I, Number: Integer;
begin
  for I := 0 to PlaceCount - 1 do
    if FState.Places[I].Selected and not FState.Places[I].Locked then Exit(True);
  for I := 0 to EdgeCount - 1 do
    if FState.Edges[I].Selected then Exit(True);
  Number := 0;
  for I := 0 to FaceCount - 1 do
    if FState.Faces[I].Selected then Inc(Number);
  Result := Number > 1;
end;

{ Groups and components anywhere in the model }

function TSketchModel.OpenPath: TIndexes;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, OpenCount);
  for I := 0 to High(Result) do
    Result[I] := FState.Open[I].Index;
end;

function TSketchModel.FindPlace(const Path: TIndexes; out Place: TSketchPlace): Boolean;
var
  Places: TSketchPlaces;
  I: Integer;
begin
  Place := Default(TSketchPlace);
  Places := FState.Places;
  if OpenCount > 0 then Places := FState.Open[0].Outer.Places;
  Result := Path <> nil;
  for I := 0 to High(Path) do
  begin
    if not InRange(Path[I], 0, High(Places)) or Places[Path[I]].Dead then Exit(False);
    Place := Places[Path[I]];
    Places := FState.Parts[Place.Part].Content.Places;
  end;
end;

function TSketchModel.GoInto(const Path: TIndexes): Boolean;
var
  Open: TIndexes;
  I, Same: Integer;
begin
  Open := OpenPath;
  Same := 0;
  while (Same < Length(Path)) and (Same < Length(Open)) and (Path[Same] = Open[Same]) do
    Inc(Same);
  while OpenCount > Same do
    ClosePart;
  for I := Same to High(Path) do
    if not InRange(Path[I], 0, PlaceCount - 1) or not OpenPart(Path[I]) then Exit(False);
  Result := True;
end;

function TSketchModel.WorldAt(const Path: TIndexes): TPlace3;
var
  I: Integer;
  Place: TSketchPlace;
begin
  Result := NoPlace3;
  for I := 1 to Length(Path) do
    if FindPlace(System.Copy(Path, 0, I), Place) then
      Result := PlaceInside(Result, Place.Place);
end;

function TSketchModel.IsFixedAt(const Path: TIndexes): Boolean;
var
  I: Integer;
  Place: TSketchPlace;
begin
  Result := False;
  for I := 1 to Length(Path) do
    Result := Result or not FindPlace(System.Copy(Path, 0, I), Place) or Place.Locked;
end;

function TSketchModel.OwnPart(const Path: TIndexes): Integer;
var
  I, Part: Integer;
  Again: Boolean;
  Places: TSketchPlaces;
begin
  Result := -1;
  Again := False;
  for I := 0 to High(Path) do
  begin
    Places := FState.Places;
    if Result >= 0 then Places := FState.Parts[Result].Content.Places;
    Part := Places[Path[I]].Part;
    { The same rule as for what is open, see StoreParts }
    Again := FState.Parts[Part].IsGroup and (Again or (CountPlaces(Part) > 1)) and
      not ((Result >= 0) and (FState.Parts[Result].Copies <> ''));
    if Again then
    begin
      SetLength(FState.Parts, PartCount + 1);
      FState.Parts[PartCount - 1] := FState.Parts[Part];
      Part := PartCount - 1;
      Places := System.Copy(Places);
      Places[Path[I]].Part := Part;
      if Result < 0 then
        FState.Places := Places
      else
      begin
        FState.Parts[Result].Content.Places := Places;
        Inc(FLastChange);
        FState.Parts[Result].Version := FLastChange;
      end;
      FBoxParts := nil;
    end;
    Result := Part;
  end;
end;

procedure TSketchModel.BeginWhole(out Path: TIndexes; out Old: TSketchContent);
var
  Outer: TSketchContent;
begin
  BeginChange;
  Path := OpenPath;
  Old := ContentOf(FState);
  FState.Parts := System.Copy(FState.Parts);
  if OpenCount = 0 then
  begin
    { What is selected is told by the old lists. }
    FState.Places := System.Copy(FState.Places);
    Exit;
  end;
  Outer := FState.Open[0].Outer;
  FState.Open := nil;
  FState.Points := System.Copy(Outer.Points);
  FState.Edges := System.Copy(Outer.Edges);
  FState.Faces := System.Copy(Outer.Faces);
  FState.Places := System.Copy(Outer.Places);
  FState.Guides := System.Copy(Outer.Guides);
  FState.Sizes := System.Copy(Outer.Sizes);
  FState.Sections := System.Copy(Outer.Sections);
end;

procedure TSketchModel.EndWhole(const Path: TIndexes; const Old: TSketchContent);
var
  I: Integer;
begin
  EndChange;
  if not GoInto(Path) or (Path = nil) then Exit;
  for I := 0 to Min(EdgeCount - 1, High(Old.Edges)) do
    FState.Edges[I].Selected := Old.Edges[I].Selected;
  for I := 0 to Min(FaceCount - 1, High(Old.Faces)) do
    FState.Faces[I].Selected := Old.Faces[I].Selected;
  for I := 0 to Min(PlaceCount - 1, High(Old.Places)) do
    FState.Places[I].Selected := Old.Places[I].Selected;
  for I := 0 to Min(GuideCount - 1, High(Old.Guides)) do
    FState.Guides[I].Selected := Old.Guides[I].Selected;
  for I := 0 to Min(SizeCount - 1, High(Old.Sizes)) do
    FState.Sizes[I].Selected := Old.Sizes[I].Selected;
  for I := 0 to Min(SectionCount - 1, High(Old.Sections)) do
    FState.Sections[I].Selected := Old.Sections[I].Selected;
end;

procedure TSketchModel.SetPlaceAt(const Path: TIndexes; const Place: TSketchPlace);
var
  Around: Integer;
  Places: TSketchPlaces;
begin
  Around := OwnPart(System.Copy(Path, 0, High(Path)));
  if Around < 0 then
  begin
    FState.Places[Path[High(Path)]] := Place;
    Exit;
  end;
  Places := System.Copy(FState.Parts[Around].Content.Places);
  Places[Path[High(Path)]] := Place;
  FState.Parts[Around].Content.Places := Places;
  TouchPart(Around);
end;

function TSketchModel.NameAt(const Path: TIndexes; const Name: string): Boolean;
var
  Place: TSketchPlace;
  Open: TIndexes;
  Old: TSketchContent;
  IsOwn: Boolean;
begin
  if not FindPlace(Path, Place) or IsFixedAt(Path) then Exit(False);
  { A component is called as its definition, unless this one has a name of its own. }
  IsOwn := FState.Parts[Place.Part].IsGroup or (Place.Name <> '');
  { A group without a name of its own is called as its part, too. }
  if IsOwn then
    Result := (Place.Name <> Name) and
      ((Place.Name <> '') or (FState.Parts[Place.Part].Name <> Name))
  else
    Result := (Name <> '') and (FState.Parts[Place.Part].Name <> Name);
  if not Result then Exit;
  BeginWhole(Open, Old);
  if IsOwn then
  begin
    Place.Name := Name;
    SetPlaceAt(Path, Place);
  end
  else
    NamePart(Place.Part, Name);
  EndWhole(Open, Old);
end;

function TSketchModel.HideAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
var
  Place: TSketchPlace;
  Open: TIndexes;
  Old: TSketchContent;
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Paths) do
    Result := Result or FindPlace(Paths[I], Place) and (Place.Hidden <> Value) and
      not IsFixedAt(Paths[I]);
  if not Result then Exit;
  BeginWhole(Open, Old);
  for I := 0 to High(Paths) do
  begin
    if not FindPlace(Paths[I], Place) or (Place.Hidden = Value) or IsFixedAt(Paths[I]) then
      Continue;
    Place.Hidden := Value;
    SetPlaceAt(Paths[I], Place);
  end;
  EndWhole(Open, Old);
end;

function TSketchModel.LockAt(const Paths: array of TIndexes; Value: Boolean): Boolean;
var
  Place: TSketchPlace;
  Open: TIndexes;
  Old: TSketchContent;
  I: Integer;

  function CanLock(const Path: TIndexes): Boolean;
  begin
    Result := FindPlace(Path, Place) and (Place.Locked <> Value) and
      not IsFixedAt(System.Copy(Path, 0, High(Path)));
  end;

begin
  Result := False;
  for I := 0 to High(Paths) do
    Result := Result or CanLock(Paths[I]);
  if not Result then Exit;
  BeginWhole(Open, Old);
  for I := 0 to High(Paths) do
  begin
    if not CanLock(Paths[I]) then Continue;
    Place.Locked := Value;
    SetPlaceAt(Paths[I], Place);
  end;
  EndWhole(Open, Old);
end;

function TSketchModel.HoldsPart(Part, Inner: Integer): Boolean;
var
  I: Integer;
begin
  Result := Part = Inner;
  with FState.Parts[Part].Content do
    for I := 0 to High(Places) do
      if not Result and not Places[I].Dead then Result := HoldsPart(Places[I].Part, Inner);
end;

function StartsWith(const Path, Start: TIndexes): Boolean;
var
  I: Integer;
begin
  Result := Length(Path) >= Length(Start);
  for I := 0 to High(Start) do
    Result := Result and (Path[I] = Start[I]);
end;

function TSketchModel.MoveInto(const Paths: array of TIndexes; const Target: TIndexes;
  out Moved: TIndexLists): Boolean;
var
  Going: TIndexLists;
  Items, Places: TSketchPlaces;
  Froms, Open, Goal: TIndexes;
  Old: TSketchContent;
  World, Back: TPlace3;
  Place, Around: TSketchPlace;
  I, J, N, Part, First: Integer;
  Inner: Boolean;

  { The path when all that is dead is gone }
  function PathAfter(const Path: TIndexes): TIndexes;
  var
    I, J: Integer;
    Places: TSketchPlaces;
  begin
    Result := System.Copy(Path);
    Places := FState.Places;
    for I := 0 to High(Path) do
    begin
      { What is open and goes away is closed. }
      if Places[Path[I]].Dead then
      begin
        SetLength(Result, I);
        Exit;
      end;
      for J := 0 to Path[I] - 1 do
        if Places[J].Dead then Dec(Result[I]);
      Places := FState.Parts[Places[Path[I]].Part].Content.Places;
    end;
  end;

begin
  Moved := nil;
  Going := nil;
  Items := nil;
  if IsFixedAt(Target) or not InvertPlace(WorldAt(Target), Back) then Exit(False);
  for I := 0 to High(Paths) do
  begin
    if not FindPlace(Paths[I], Place) or IsFixedAt(Paths[I]) then Continue;
    { It goes along with what it is in, and what is there already stays. }
    Inner := StartsWith(Target, System.Copy(Paths[I], 0, High(Paths[I]))) and
      (Length(Target) = High(Paths[I]));
    for J := 0 to High(Paths) do
      Inner := Inner or (J <> I) and StartsWith(Paths[I], Paths[J]) and
        ((Length(Paths[I]) > Length(Paths[J])) or (J < I));
    if Inner then Continue;
    if StartsWith(Target, Paths[I]) or
      FindPlace(Target, Around) and HoldsPart(Place.Part, Around.Part) then Exit(False);
    { The component around the target can be in what is moved at another place. }
    for J := 1 to High(Target) do
      if FindPlace(System.Copy(Target, 0, J), Around) and
        HoldsPart(Place.Part, Around.Part) then Exit(False);
    World := PlaceInside(WorldAt(System.Copy(Paths[I], 0, High(Paths[I]))), Place.Place);
    Place.Place := PlaceInside(Back, World);
    Place.Selected := False;
    Going := Going + [Paths[I]];
    Items := Items + [Place];
  end;
  Result := Going <> nil;
  if not Result then Exit;
  BeginWhole(Open, Old);
  Froms := nil;
  SetLength(Froms, Length(Going));
  N := 0;
  for I := 0 to High(Going) do
  begin
    { The same one can be told by two copies of the component that it is in. }
    if not FindPlace(Going[I], Place) then Continue;
    Items[N] := Items[I];
    Place.Dead := True;
    SetPlaceAt(Going[I], Place);
    Froms[N] := OwnPart(System.Copy(Going[I], 0, High(Going[I])));
    Inc(N);
  end;
  SetLength(Items, N);
  SetLength(Froms, N);
  Part := OwnPart(Target);
  Goal := PathAfter(Target);
  Open := PathAfter(Open);
  for I := 0 to High(Froms) do
  begin
    { The model itself drops them at the end of the change. }
    if Froms[I] < 0 then Continue;
    Places := System.Copy(FState.Parts[Froms[I]].Content.Places);
    N := 0;
    for J := 0 to High(Places) do
      if not Places[J].Dead then
      begin
        Places[N] := Places[J];
        Inc(N);
      end;
    SetLength(Places, N);
    FState.Parts[Froms[I]].Content.Places := Places;
    TouchPart(Froms[I]);
  end;
  if Part < 0 then
  begin
    First := 0;
    for I := 0 to PlaceCount - 1 do
      if not FState.Places[I].Dead then Inc(First);
    FState.Places := FState.Places + Items;
  end
  else
  begin
    First := Length(FState.Parts[Part].Content.Places);
    FState.Parts[Part].Content.Places := FState.Parts[Part].Content.Places + Items;
    TouchPart(Part);
  end;
  SetLength(Moved, Length(Items));
  for I := 0 to High(Moved) do
    Moved[I] := Goal + [First + I];
  { The numbers of the places are others now. }
  Old := Default(TSketchContent);
  EndWhole(Open, Old);
  SelectNone;
  if (Length(Goal) = Length(Open)) and StartsWith(Goal, Open) then
    for I := 0 to High(Items) do
      SelectPlace(First + I, True);
end;

{ Components }

procedure TSketchModel.CountPart(Part: Integer; out Edges, Faces: Integer);
var
  Content: TSketchContent;
  I, MoreEdges, MoreFaces: Integer;
begin
  Edges := 0;
  Faces := 0;
  Content := FState.Parts[Part].Content;
  for I := 0 to High(Content.Edges) do
    if not Content.Edges[I].Dead then Inc(Edges);
  for I := 0 to High(Content.Faces) do
    if not Content.Faces[I].Dead then Inc(Faces);
  for I := 0 to High(Content.Places) do
  begin
    if Content.Places[I].Dead then Continue;
    CountPart(Content.Places[I].Part, MoreEdges, MoreFaces);
    Inc(Edges, MoreEdges);
    Inc(Faces, MoreFaces);
  end;
end;

procedure TSketchModel.SelectPlacesOf(Part: Integer);
var
  I: Integer;
begin
  SelectNone;
  for I := 0 to PlaceCount - 1 do
    FState.Places[I].Selected := (FState.Places[I].Part = Part) and IsShown(FState.Places[I]);
end;

procedure TSketchModel.NamePart(Part: Integer; const Name: string);
begin
  FState.Parts[Part].Name := Name;
end;

function TSketchModel.CanPut(Part: Integer): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to OpenCount - 1 do
    Result := Result and
      not HoldsPart(Part, FState.Open[I].Outer.Places[FState.Open[I].Index].Part);
end;

function TSketchModel.ReplaceSelected(Part: Integer): Integer;
var
  Place: ^TSketchPlace;
  I: Integer;
begin
  Result := 0;
  if not CanPut(Part) then Exit;
  for I := 0 to PlaceCount - 1 do
  begin
    Place := @FState.Places[I];
    if Place.Dead or Place.Locked or not Place.Selected or (Place.Part = Part) then Continue;
    Place.Part := Part;
    { That was the name of the other one. }
    Place.Name := '';
    Inc(Result);
  end;
end;

end.
