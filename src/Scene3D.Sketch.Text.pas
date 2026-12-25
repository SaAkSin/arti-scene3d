{ Puts the texts of a drawing in lines, and those on the graphics card. }
unit Scene3D.Sketch.Text;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Vcl.Graphics, Scene3D.Geometry, Scene3D.Painter, Scene3D.Sketch.Drawing;

type
  { A piece with letters of one size. The sizes are in heights of a capital letter at the
    beginning of the text, from the place of the text. }
  TTextPiece = record
    Text: string;
    X, Y, Size: Double;
  end;
  TTextPieces = array of TTextPiece;

{ Breaks lines and puts them where Align and Stand say. Letters tells how wide they are. }
function LayText(const Text: TDrawingText; Letters: TSceneText): TTextPieces;
{ Replaces what is in Into, except its origin }
procedure ShowTexts(const Drawing: TSketchDrawing; Into: TSceneText; Color: TColor);

implementation

function LayText(const Text: TDrawingText; Letters: TSceneText): TTextPieces;
var
  Count, LineStart, LineNumber: Integer;
  { The upper side of the line, where it stands, and where the first one does }
  X, Top, Base, FirstBase, Size: Double;
  Piece: string;

  procedure Flush;
  begin
    if Piece = '' then Exit;
    if Count = Length(Result) then
      SetLength(Result, Max(4, Count * 2));
    Result[Count].Text := Piece;
    Result[Count].X := X;
    Result[Count].Y := 0;
    Result[Count].Size := Size;
    X := X + Letters.TextWidth(Piece) * Size;
    Inc(Count);
    Piece := '';
  end;

  procedure EndLine;
  var
    I: Integer;
    LineSize, Move: Double;
  begin
    Flush;
    { An empty line is as high as its letters would be. }
    LineSize := Size;
    if Count > LineStart then
      LineSize := 0;
    for I := LineStart to Count - 1 do
      LineSize := Max(LineSize, Result[I].Size);
    Base := Top - LineSize;
    if LineNumber = 0 then FirstBase := Base;
    Move := 0;
    if Text.Align = taMiddle then Move := -X / 2;
    if Text.Align = taEnd then Move := -X;
    for I := LineStart to Count - 1 do
    begin
      Result[I].X := Result[I].X + Move;
      Result[I].Y := Base;
    end;
    LineStart := Count;
    Inc(LineNumber);
    X := 0;
    Top := Top - Text.Spacing * LineSize;
  end;

  { The next word with the spaces after it. Letters of East Asia can stand alone. }
  function NextWord(var Index: Integer): string;
  var
    Start: Integer;

    function IsWide: Boolean;
    begin
      Result := Text.Text[Index] in [#$E2..#$ED];
    end;

  begin
    Start := Index;
    if IsWide then
      Inc(Index, 3)
    else
      while (Index <= Length(Text.Text)) and (Text.Text[Index] > ' ') and
        ((Index = Start) or not IsWide) do
        Inc(Index);
    while (Index <= Length(Text.Text)) and (Text.Text[Index] = ' ') do
      Inc(Index);
    Index := Min(Index, Length(Text.Text) + 1);
    if Index = Start then Inc(Index);
    Result := Copy(Text.Text, Start, Index - Start);
  end;

var
  Index, I, Stop: Integer;
  Word: string;
  Settings: TFormatSettings;
  Move: Double;
begin
  Result := nil;
  Count := 0;
  LineStart := 0;
  X := 0;
  Top := 0;
  Base := 0;
  FirstBase := 0;
  LineNumber := 0;
  Size := 1;
  Piece := '';
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  Index := 1;
  while Index <= Length(Text.Text) do
    case Text.Text[Index] of
      #10:
        begin
          EndLine;
          Inc(Index);
        end;
      #2:
        begin
          Flush;
          Stop := Pos(#3, Text.Text, Index);
          if Stop = 0 then Break;
          Size := EnsureRange(StrToFloatDef(Copy(Text.Text, Index + 1, Stop - Index - 1), 1,
            Settings), 0.01, 100);
          Index := Stop + 1;
        end;
    else
      Word := NextWord(Index);
      { Spaces at the end of a line may stand out. }
      if (Text.Wrap > 0) and ((Count > LineStart) or (Piece <> '')) and
        (X + Letters.TextWidth(Piece + TrimRight(Word)) * Size > Text.Wrap * 1.001) then
        EndLine;
      Piece := Piece + Word;
    end;
  EndLine;
  SetLength(Result, Count);
  case Text.Stand of
    tsBottom: Move := -Base;
    tsCenter: Move := -Base / 2;
    tsTop: Move := 0;
  else
    Move := -FirstBase;
  end;
  for I := 0 to Count - 1 do
    Result[I].Y := Result[I].Y + Move;
end;

procedure ShowTexts(const Drawing: TSketchDrawing; Into: TSceneText; Color: TColor);
var
  Pieces: TTextPieces;
  I, J: Integer;
  Across, Up, Place: TVector3;
begin
  for I := 0 to High(Drawing.Texts) do
    with Drawing.Texts[I] do
    begin
      Pieces := LayText(Drawing.Texts[I], Into);
      Across := Add3(Scale3(Drawing.Across, AcrossX), Scale3(Drawing.Up, AcrossY));
      Up := Add3(Scale3(Drawing.Across, UpX), Scale3(Drawing.Up, UpY));
      Place := DrawingPoint(Drawing, X, Y);
      for J := 0 to High(Pieces) do
        Into.AddText(Add3(Place, Add3(Scale3(Across, Pieces[J].X), Scale3(Up, Pieces[J].Y))),
          Scale3(Across, Pieces[J].Size), Scale3(Up, Pieces[J].Size), Pieces[J].Text, Color);
    end;
end;

end.
