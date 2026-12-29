{ The outlines of letters, from the fonts of the system: Core Text on macOS, GDI on
  Windows, and Pango with Cairo elsewhere. All find letters that a font lacks in another one.
  The libraries are only loaded when somebody asks for letters. }
unit Scene3D.Sketch.Outlines;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model;

type
  TLetterFont = record
    Name: string;
    Bold, Italic: Boolean;
  end;

  { One line of text. It stands on the X axis and begins at the origin. }
  TLetterLine = record
    { Closed, and curves have become short straight lines. Seen from the front, an outline
      goes around what it fills in the other direction than around a hole. Outlines can
      overlap. }
    Loops: array of TVectors;
    { To where the next letter would begin }
    Width: Double;
  end;

  TOutlineFinder = function(const Text: string; const Font: TLetterFont;
    out Line: TLetterLine; out LineStep: Double): Boolean;

var
  { In place of the system, for tests without fonts }
  OutlineFinder: TOutlineFinder = nil;

{ The letters are as large as the font is with a size of 1000. LineStep is how far one line is
  below the other. False when the system has no such library. }
function FindOutlines(const Text: string; const Font: TLetterFont; out Line: TLetterLine;
  out LineStep: Double): Boolean;

implementation

uses
  {$ifdef WINDOWS}Windows,{$endif} dynlibs;

const
  FontSize = 1000;
  { A curve becomes a line for each part of so many degrees. }
  CurveAngle = 20;
  MaxCurveParts = 12;

type
  { Takes the steps of a path }
  TLoopMaker = record
    Line: TLetterLine;
    Points: TVectors;
    Count: Integer;
    { Added to every point }
    X, Y: Double;
    { -1 when Y goes down }
    Up: Double;
    procedure Add(AX, AY: Double);
    procedure Curve(X1, Y1, X2, Y2, X3, Y3: Double);
    procedure Quad(X1, Y1, X2, Y2: Double);
    procedure Finish;
  end;
  PLoopMaker = ^TLoopMaker;

procedure TLoopMaker.Add(AX, AY: Double);
var
  P: TVector3;
begin
  P := Vector3(AX + X, AY * Up + Y, 0);
  if (Count > 0) and (Length3(Sub3(Points[Count - 1], P)) < 1e-3) then Exit;
  if Count = Length(Points) then SetLength(Points, Count * 2 + 16);
  Points[Count] := P;
  Inc(Count);
end;

{ The points are as they come, without X, Y and Up. }
procedure TLoopMaker.Curve(X1, Y1, X2, Y2, X3, Y3: Double);
var
  X0, Y0, T, S, Turn: Double;
  I, Parts: Integer;

  function Between(AX, AY, BX, BY: Double): Double;
  begin
    if (Abs(AX) + Abs(AY) < 1e-6) or (Abs(BX) + Abs(BY) < 1e-6) then Exit(0);
    Result := Abs(ArcTan2(AX * BY - AY * BX, AX * BX + AY * BY));
  end;

begin
  if Count = 0 then Exit;
  X0 := Points[Count - 1].X - X;
  Y0 := (Points[Count - 1].Y - Y) * Up;
  Turn := Between(X1 - X0, Y1 - Y0, X2 - X1, Y2 - Y1) + Between(X2 - X1, Y2 - Y1, X3 - X2, Y3 - Y2);
  Parts := EnsureRange(Ceil(RadToDeg(Turn) / CurveAngle - 0.01), 1, MaxCurveParts);
  for I := 1 to Parts do
  begin
    T := I / Parts;
    S := 1 - T;
    Add(S * S * S * X0 + 3 * S * S * T * X1 + 3 * S * T * T * X2 + T * T * T * X3,
      S * S * S * Y0 + 3 * S * S * T * Y1 + 3 * S * T * T * Y2 + T * T * T * Y3);
  end;
end;

procedure TLoopMaker.Quad(X1, Y1, X2, Y2: Double);
var
  X0, Y0: Double;
begin
  if Count = 0 then Exit;
  X0 := Points[Count - 1].X - X;
  Y0 := (Points[Count - 1].Y - Y) * Up;
  Curve(X0 + (X1 - X0) * 2 / 3, Y0 + (Y1 - Y0) * 2 / 3, X2 + (X1 - X2) * 2 / 3,
    Y2 + (Y1 - Y2) * 2 / 3, X2, Y2);
end;

procedure TLoopMaker.Finish;
begin
  while (Count > 1) and (Length3(Sub3(Points[Count - 1], Points[0])) < 1e-3) do
    Dec(Count);
  if Count > 2 then
  begin
    SetLength(Line.Loops, Length(Line.Loops) + 1);
    Line.Loops[High(Line.Loops)] := System.Copy(Points, 0, Count);
  end;
  Count := 0;
end;

{ Whether all of the functions are there }
function LoadAll(Handle: TLibHandle; const Names: array of string;
  const Methods: array of PPointer): Boolean;
var
  I: Integer;
begin
  Result := Handle <> NilHandle;
  if not Result then Exit;
  for I := 0 to High(Names) do
  begin
    Methods[I]^ := GetProcedureAddress(Handle, Names[I]);
    Result := Result and (Methods[I]^ <> nil);
  end;
end;

var
  Tried, Loaded: Boolean;

{$ifdef DARWIN}
type
  TCGPoint = record
    X, Y: Double;
  end;
  PCGPoint = ^TCGPoint;
  TPathElement = record
    Kind: Integer;
    Points: PCGPoint;
  end;
  PPathElement = ^TPathElement;
  TPathStep = procedure(Maker: PLoopMaker; Element: PPathElement); cdecl;

const
  BoldTrait = 2;
  ItalicTrait = 1;

var
  CFRelease: procedure(Item: Pointer); cdecl;
  CFStringCreateWithCharacters: function(Allocator: Pointer; Text: PWideChar;
    Count: Int64): Pointer; cdecl;
  CFDictionaryCreate: function(Allocator: Pointer; Keys, Values: PPointer; Count: Int64;
    KeyCalls, ValueCalls: Pointer): Pointer; cdecl;
  CFDictionaryGetValue: function(Dictionary, Key: Pointer): Pointer; cdecl;
  CFAttributedStringCreate: function(Allocator, Text, Attributes: Pointer): Pointer; cdecl;
  CFArrayGetCount: function(Items: Pointer): Int64; cdecl;
  CFArrayGetValueAtIndex: function(Items: Pointer; Index: Int64): Pointer; cdecl;
  KeyCalls, ValueCalls: Pointer;
  CTFontCreateWithName: function(Name: Pointer; Size: Double; Matrix: Pointer): Pointer; cdecl;
  CTFontCreateCopyWithSymbolicTraits: function(Font: Pointer; Size: Double; Matrix: Pointer;
    Traits, Mask: Cardinal): Pointer; cdecl;
  CTFontGetAscent, CTFontGetDescent, CTFontGetLeading: function(Font: Pointer): Double; cdecl;
  CTFontCreatePathForGlyph: function(Font: Pointer; Glyph: Word; Matrix: Pointer): Pointer;
    cdecl;
  CTLineCreateWithAttributedString: function(Text: Pointer): Pointer; cdecl;
  CTLineGetGlyphRuns: function(Line: Pointer): Pointer; cdecl;
  CTLineGetTypographicBounds: function(Line, Ascent, Descent, Leading: Pointer): Double; cdecl;
  CTRunGetGlyphCount: function(Run: Pointer): Int64; cdecl;
  { The range is two numbers. From 0, 0 of them are all. }
  CTRunGetGlyphs: procedure(Run: Pointer; First, Count: Int64; Glyphs: PWord); cdecl;
  CTRunGetPositions: procedure(Run: Pointer; First, Count: Int64; Places: PCGPoint); cdecl;
  CTRunGetAttributes: function(Run: Pointer): Pointer; cdecl;
  FontAttribute: PPointer;
  CGPathApply: procedure(Path: Pointer; Maker: PLoopMaker; Step: TPathStep); cdecl;

function LoadSystem: Boolean;
const
  Folder = '/System/Library/Frameworks/';
begin
  Result := LoadAll(LoadLibrary(Folder + 'CoreFoundation.framework/CoreFoundation'),
    ['CFRelease', 'CFStringCreateWithCharacters', 'CFDictionaryCreate', 'CFDictionaryGetValue',
    'CFAttributedStringCreate', 'CFArrayGetCount', 'CFArrayGetValueAtIndex',
    'kCFTypeDictionaryKeyCallBacks', 'kCFTypeDictionaryValueCallBacks'],
    [@@CFRelease, @@CFStringCreateWithCharacters, @@CFDictionaryCreate, @@CFDictionaryGetValue,
    @@CFAttributedStringCreate, @@CFArrayGetCount, @@CFArrayGetValueAtIndex, @KeyCalls,
    @ValueCalls]) and
    LoadAll(LoadLibrary(Folder + 'CoreText.framework/CoreText'),
    ['CTFontCreateWithName', 'CTFontCreateCopyWithSymbolicTraits', 'CTFontGetAscent',
    'CTFontGetDescent', 'CTFontGetLeading', 'CTFontCreatePathForGlyph',
    'CTLineCreateWithAttributedString', 'CTLineGetGlyphRuns', 'CTLineGetTypographicBounds',
    'CTRunGetGlyphCount', 'CTRunGetGlyphs', 'CTRunGetPositions', 'CTRunGetAttributes',
    'kCTFontAttributeName'],
    [@@CTFontCreateWithName, @@CTFontCreateCopyWithSymbolicTraits, @@CTFontGetAscent,
    @@CTFontGetDescent, @@CTFontGetLeading, @@CTFontCreatePathForGlyph,
    @@CTLineCreateWithAttributedString, @@CTLineGetGlyphRuns, @@CTLineGetTypographicBounds,
    @@CTRunGetGlyphCount, @@CTRunGetGlyphs, @@CTRunGetPositions, @@CTRunGetAttributes,
    @FontAttribute]) and
    LoadAll(LoadLibrary(Folder + 'CoreGraphics.framework/CoreGraphics'),
    ['CGPathApply'], [@@CGPathApply]);
end;

procedure TakeStep(Maker: PLoopMaker; Element: PPathElement); cdecl;
var
  P: PCGPoint;
begin
  P := Element.Points;
  case Element.Kind of
    0:
      begin
        Maker.Finish;
        Maker.Add(P[0].X, P[0].Y);
      end;
    1: Maker.Add(P[0].X, P[0].Y);
    2: Maker.Quad(P[0].X, P[0].Y, P[1].X, P[1].Y);
    3: Maker.Curve(P[0].X, P[0].Y, P[1].X, P[1].Y, P[2].X, P[2].Y);
    4: Maker.Finish;
  end;
end;

function SystemOutlines(const Text: string; const Font: TLetterFont; out Line: TLetterLine;
  out LineStep: Double): Boolean;
var
  Maker: TLoopMaker;
  Wide: UnicodeString;
  Name, Words, Face, Other, Attributes, Marked, Whole, Runs, Run, Path, Key: Pointer;
  Traits: Cardinal;
  I, J: Integer;
  Glyphs: array of Word;
  Places: array of TCGPoint;
begin
  Maker := Default(TLoopMaker);
  Maker.Up := 1;
  Wide := UTF8Decode(Font.Name);
  Name := CFStringCreateWithCharacters(nil, PWideChar(Wide), Length(Wide));
  Face := CTFontCreateWithName(Name, FontSize, nil);
  CFRelease(Name);
  Traits := 0;
  if Font.Bold then Traits := BoldTrait;
  if Font.Italic then Traits := Traits or ItalicTrait;
  if Traits <> 0 then
  begin
    { Nil when the font has no such letters }
    Other := CTFontCreateCopyWithSymbolicTraits(Face, 0, nil, Traits, Traits);
    if Other <> nil then
    begin
      CFRelease(Face);
      Face := Other;
    end;
  end;
  LineStep := CTFontGetAscent(Face) + CTFontGetDescent(Face) + CTFontGetLeading(Face);
  Key := FontAttribute^;
  Attributes := CFDictionaryCreate(nil, @Key, @Face, 1, KeyCalls, ValueCalls);
  Wide := UTF8Decode(Text);
  Words := CFStringCreateWithCharacters(nil, PWideChar(Wide), Length(Wide));
  Marked := CFAttributedStringCreate(nil, Words, Attributes);
  Whole := CTLineCreateWithAttributedString(Marked);
  Maker.Line.Width := CTLineGetTypographicBounds(Whole, nil, nil, nil);
  Runs := CTLineGetGlyphRuns(Whole);
  for I := 0 to CFArrayGetCount(Runs) - 1 do
  begin
    Run := CFArrayGetValueAtIndex(Runs, I);
    Glyphs := nil;
    Places := nil;
    SetLength(Glyphs, CTRunGetGlyphCount(Run));
    SetLength(Places, Length(Glyphs));
    if Glyphs = nil then Continue;
    CTRunGetGlyphs(Run, 0, 0, @Glyphs[0]);
    CTRunGetPositions(Run, 0, 0, @Places[0]);
    { Not always the one that was asked for }
    Other := CFDictionaryGetValue(CTRunGetAttributes(Run), Key);
    if Other = nil then Other := Face;
    for J := 0 to High(Glyphs) do
    begin
      Path := CTFontCreatePathForGlyph(Other, Glyphs[J], nil);
      { A space has none. }
      if Path = nil then Continue;
      Maker.X := Places[J].X;
      Maker.Y := Places[J].Y;
      CGPathApply(Path, @Maker, TakeStep);
      Maker.Finish;
      CFRelease(Path);
    end;
  end;
  CFRelease(Whole);
  CFRelease(Marked);
  CFRelease(Words);
  CFRelease(Attributes);
  CFRelease(Face);
  Line := Maker.Line;
  Result := True;
end;
{$else}
{$ifdef WINDOWS}
{ Free Pascal does not have it. }
function GetGlyphIndicesW(DC: HDC; Text: PWideChar; Count: LongInt; Glyphs: PWord;
  Flags: DWORD): DWORD; stdcall; external 'gdi32.dll';

const
  { The path has whole numbers, so the letters are larger there. }
  Finer = 8;
  { Where to look for letters that the font lacks }
  OtherFonts: array[0..3] of string = ('Malgun Gothic', 'Segoe UI', 'Segoe UI Symbol',
    'Microsoft YaHei');

function LoadSystem: Boolean;
begin
  Result := True;
end;

function MakeFont(const Name: string; const Font: TLetterFont): HFONT;
var
  Data: TLogFontW;
  Wide: UnicodeString;
begin
  FillChar(Data, SizeOf(Data), 0);
  Data.lfHeight := -FontSize * Finer;
  Data.lfWeight := FW_NORMAL;
  if Font.Bold then Data.lfWeight := FW_BOLD;
  Data.lfItalic := Ord(Font.Italic);
  Data.lfCharSet := DEFAULT_CHARSET;
  { Only letters with outlines }
  Data.lfOutPrecision := OUT_OUTLINE_PRECIS;
  Wide := System.Copy(UTF8Decode(Name), 1, LF_FACESIZE - 1);
  if Wide <> '' then
    Move(Wide[1], Data.lfFaceName[0], Length(Wide) * SizeOf(WideChar));
  Result := CreateFontIndirectW(@Data);
end;

{ How many of the characters from First on the chosen font has }
function CountKnown(DC: HDC; const Text: UnicodeString; First: Integer): Integer;
const
  MarkMissing = 1;
var
  Glyphs: array of Word;
  I: Integer;
begin
  Result := 0;
  Glyphs := nil;
  SetLength(Glyphs, Length(Text) - First + 1);
  if GetGlyphIndicesW(DC, @Text[First], Length(Glyphs), @Glyphs[0], MarkMissing) = GDI_ERROR then
    Exit(Length(Glyphs));
  for I := 0 to High(Glyphs) do
  begin
    if Glyphs[I] = $FFFF then Break;
    Inc(Result);
  end;
end;

function SystemOutlines(const Text: string; const Font: TLetterFont; out Line: TLetterLine;
  out LineStep: Double): Boolean;
var
  Maker: TLoopMaker;
  Wide: UnicodeString;
  DC: HDC;
  Before: HGDIOBJ;
  Fonts: array[0..High(OtherFonts) + 1] of HFONT;
  Metrics: TTextMetricW;
  Size: TSize;
  Points: array of TPoint;
  Kinds: array of Byte;
  I, First, Count, Known, Place: Integer;

  function X(Index: Integer): Double;
  begin
    Result := Points[Index].X / Finer;
  end;

  function Y(Index: Integer): Double;
  begin
    Result := Points[Index].Y / Finer;
  end;

begin
  Maker := Default(TLoopMaker);
  Maker.Up := -1;
  Wide := UTF8Decode(Text);
  Points := nil;
  Kinds := nil;
  DC := CreateCompatibleDC(0);
  if DC = 0 then Exit(False);
  Fonts[0] := MakeFont(Font.Name, Font);
  for I := 0 to High(OtherFonts) do
    Fonts[I + 1] := MakeFont(OtherFonts[I], Font);
  Before := SelectObject(DC, Fonts[0]);
  GetTextMetricsW(DC, @Metrics);
  LineStep := (Metrics.tmHeight + Metrics.tmExternalLeading) / Finer;
  SetTextAlign(DC, TA_BASELINE or TA_LEFT);
  { Or the path gets a box around the letters }
  SetBkMode(DC, TRANSPARENT);
  Place := 0;
  First := 1;
  BeginPath(DC);
  while First <= Length(Wide) do
  begin
    { As much as possible in the font that was asked for, and the rest in the first one that
      has it }
    Known := 0;
    for I := 0 to High(Fonts) do
    begin
      SelectObject(DC, Fonts[I]);
      Known := CountKnown(DC, Wide, First);
      if Known > 0 then Break;
    end;
    if Known = 0 then
    begin
      { Nobody has it. Characters with two units stay together. }
      SelectObject(DC, Fonts[0]);
      Known := 1;
      if (Wide[First] >= #$D800) and (Wide[First] <= #$DBFF) and (First < Length(Wide)) then
        Known := 2;
    end
    else if I > 0 then
    begin
      { Go back to the first font as soon as it can go on. }
      SelectObject(DC, Fonts[0]);
      Count := 1;
      while (Count < Known) and (CountKnown(DC, Wide, First + Count) = 0) do
        Inc(Count);
      Known := Count;
      SelectObject(DC, Fonts[I]);
    end;
    TextOutW(DC, Place, 0, @Wide[First], Known);
    Size := Default(TSize);
    GetTextExtentPoint32W(DC, @Wide[First], Known, @Size);
    Inc(Place, Size.cx);
    Inc(First, Known);
  end;
  EndPath(DC);
  Maker.Line.Width := Place / Finer;
  Count := GetPath(DC, nil, nil, 0);
  if Count > 0 then
  begin
    SetLength(Points, Count);
    SetLength(Kinds, Count);
    Count := GetPath(DC, @Points[0], @Kinds[0], Count);
  end;
  I := 0;
  while I < Count do
  begin
    case Kinds[I] and not PT_CLOSEFIGURE of
      PT_MOVETO:
        begin
          Maker.Finish;
          Maker.Add(X(I), Y(I));
        end;
      PT_LINETO: Maker.Add(X(I), Y(I));
      PT_BEZIERTO:
        begin
          if I + 2 >= Count then Break;
          Maker.Curve(X(I), Y(I), X(I + 1), Y(I + 1), X(I + 2), Y(I + 2));
          Inc(I, 2);
        end;
    end;
    if Kinds[I] and PT_CLOSEFIGURE <> 0 then
      Maker.Finish;
    Inc(I);
  end;
  Maker.Finish;
  SelectObject(DC, Before);
  for I := 0 to High(Fonts) do
    DeleteObject(Fonts[I]);
  DeleteDC(DC);
  Line := Maker.Line;
  Result := True;
end;
{$else}
const
  PangoScale = 1024;
  BoldWeight = 700;
  ItalicStyle = 2;

type
  TPangoBox = record
    X, Y, Width, Height: Integer;
  end;
  { Either what follows, or a point }
  TCairoData = record
    case Boolean of
      False: (Kind, Count: Integer);
      True: (X, Y: Double);
  end;
  PCairoData = ^TCairoData;
  TCairoPath = record
    Status: Integer;
    Data: PCairoData;
    Count: Integer;
  end;
  PCairoPath = ^TCairoPath;

var
  cairo_image_surface_create: function(Format, Width, Height: Integer): Pointer; cdecl;
  cairo_create: function(Surface: Pointer): Pointer; cdecl;
  cairo_destroy, cairo_surface_destroy: procedure(Item: Pointer); cdecl;
  cairo_move_to: procedure(Cairo: Pointer; X, Y: Double); cdecl;
  cairo_copy_path: function(Cairo: Pointer): PCairoPath; cdecl;
  cairo_path_destroy: procedure(Path: PCairoPath); cdecl;
  pango_cairo_create_layout: function(Cairo: Pointer): Pointer; cdecl;
  pango_cairo_layout_line_path: procedure(Cairo, Line: Pointer); cdecl;
  pango_font_description_new: function: Pointer; cdecl;
  pango_font_description_free: procedure(Font: Pointer); cdecl;
  pango_font_description_set_family: procedure(Font: Pointer; Name: PAnsiChar); cdecl;
  pango_font_description_set_weight, pango_font_description_set_style:
    procedure(Font: Pointer; Value: Integer); cdecl;
  pango_font_description_set_absolute_size: procedure(Font: Pointer; Size: Double); cdecl;
  pango_layout_set_font_description: procedure(Layout, Font: Pointer); cdecl;
  pango_layout_set_text: procedure(Layout: Pointer; Text: PAnsiChar; Count: Integer); cdecl;
  pango_layout_get_line_readonly: function(Layout: Pointer; Index: Integer): Pointer; cdecl;
  pango_layout_get_extents: procedure(Layout: Pointer; Ink: Pointer;
    out Box: TPangoBox); cdecl;
  g_object_unref: procedure(Item: Pointer); cdecl;

function LoadSystem: Boolean;
begin
  Result := LoadAll(LoadLibrary('libcairo.so.2'),
    ['cairo_image_surface_create', 'cairo_create', 'cairo_destroy', 'cairo_surface_destroy',
    'cairo_move_to', 'cairo_copy_path', 'cairo_path_destroy'],
    [@@cairo_image_surface_create, @@cairo_create, @@cairo_destroy, @@cairo_surface_destroy,
    @@cairo_move_to, @@cairo_copy_path, @@cairo_path_destroy]) and
    LoadAll(LoadLibrary('libpangocairo-1.0.so.0'),
    ['pango_cairo_create_layout', 'pango_cairo_layout_line_path'],
    [@@pango_cairo_create_layout, @@pango_cairo_layout_line_path]) and
    LoadAll(LoadLibrary('libpango-1.0.so.0'),
    ['pango_font_description_new', 'pango_font_description_free',
    'pango_font_description_set_family', 'pango_font_description_set_weight',
    'pango_font_description_set_style', 'pango_font_description_set_absolute_size',
    'pango_layout_set_font_description', 'pango_layout_set_text',
    'pango_layout_get_line_readonly', 'pango_layout_get_extents'],
    [@@pango_font_description_new, @@pango_font_description_free,
    @@pango_font_description_set_family, @@pango_font_description_set_weight,
    @@pango_font_description_set_style, @@pango_font_description_set_absolute_size,
    @@pango_layout_set_font_description, @@pango_layout_set_text,
    @@pango_layout_get_line_readonly, @@pango_layout_get_extents]) and
    LoadAll(LoadLibrary('libgobject-2.0.so.0'), ['g_object_unref'], [@@g_object_unref]);
end;

function SystemOutlines(const Text: string; const Font: TLetterFont; out Line: TLetterLine;
  out LineStep: Double): Boolean;
var
  Maker: TLoopMaker;
  Surface, Cairo, Layout, Face: Pointer;
  Path: PCairoPath;
  D: PCairoData;
  Box: TPangoBox;
  I: Integer;
begin
  Maker := Default(TLoopMaker);
  Maker.Up := -1;
  { Nothing is drawn on it. }
  Surface := cairo_image_surface_create(0, 1, 1);
  Cairo := cairo_create(Surface);
  Layout := pango_cairo_create_layout(Cairo);
  Face := pango_font_description_new;
  pango_font_description_set_family(Face, PAnsiChar(AnsiString(Font.Name)));
  if Font.Bold then pango_font_description_set_weight(Face, BoldWeight);
  if Font.Italic then pango_font_description_set_style(Face, ItalicStyle);
  pango_font_description_set_absolute_size(Face, FontSize * PangoScale);
  pango_layout_set_font_description(Layout, Face);
  pango_layout_set_text(Layout, PAnsiChar(AnsiString(Text)), Length(Text));
  pango_layout_get_extents(Layout, nil, Box);
  Maker.Line.Width := Box.Width / PangoScale;
  LineStep := Box.Height / PangoScale;
  cairo_move_to(Cairo, 0, 0);
  pango_cairo_layout_line_path(Cairo, pango_layout_get_line_readonly(Layout, 0));
  Path := cairo_copy_path(Cairo);
  I := 0;
  while I < Path.Count do
  begin
    D := Path.Data + I;
    case D.Kind of
      0:
        begin
          Maker.Finish;
          Maker.Add(D[1].X, D[1].Y);
        end;
      1: Maker.Add(D[1].X, D[1].Y);
      2: Maker.Curve(D[1].X, D[1].Y, D[2].X, D[2].Y, D[3].X, D[3].Y);
      3: Maker.Finish;
    end;
    Inc(I, D.Count);
  end;
  Maker.Finish;
  cairo_path_destroy(Path);
  pango_font_description_free(Face);
  g_object_unref(Layout);
  cairo_destroy(Cairo);
  cairo_surface_destroy(Surface);
  Line := Maker.Line;
  Result := True;
end;
{$endif}
{$endif}

function FindOutlines(const Text: string; const Font: TLetterFont; out Line: TLetterLine;
  out LineStep: Double): Boolean;
begin
  Line := Default(TLetterLine);
  LineStep := 0;
  if Assigned(OutlineFinder) then
    Exit(OutlineFinder(Text, Font, Line, LineStep));
  if not Tried then
  begin
    Tried := True;
    Loaded := LoadSystem;
  end;
  Result := Loaded and SystemOutlines(Text, Font, Line, LineStep);
end;

end.
