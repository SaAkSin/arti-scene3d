{ Lengths and angles as the user reads and types them. Lengths are in millimeters inside. }
unit Scene3D.Sketch.Units;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math;

type
  { Lengths with a point, in feet and inches as 5' 3 1/2", in feet, or in inches with a
    fraction }
  TUnitFormat = (ufDecimal, ufArchitectural, ufEngineering, ufFractional);
  TLengthUnit = (luMillimeter, luCentimeter, luMeter, luInch, luFoot, luYard);
  { For areas and volumes. With suLength they go with the lengths. }
  TSpaceUnit = (suLength, suMillimeter, suCentimeter, suMeter, suInch, suFoot, suYard);

  { How the lengths, areas, volumes and angles of a model are written }
  TSketchUnits = record
    Format: TUnitFormat;
    { Only counts for a decimal format }
    LengthUnit: TLengthUnit;
    { The digits after the point. For a fraction 3 is an eighth, 4 a sixteenth and so on. }
    Precision: Integer;
    { Decimal lengths without their unit }
    Bare: Boolean;
    { The digits only count when the unit does not go with the lengths. }
    AreaUnit, VolumeUnit: TSpaceUnit;
    AreaPrecision, VolumePrecision: Integer;
    { The digits of degrees }
    AnglePrecision: Integer;
  end;

  TTypedKind = (tkNone, tkLength, tkFactor, tkSides, tkCopies, tkParts);

  TTypedValue = record
    Kind: TTypedKind;
    { Lengths are in millimeters, and Plain is what was typed, for angles and factors. }
    Value, Plain: Double;
  end;
  TTypedValues = array of TTypedValue;

const
  Millimeters: TSketchUnits = (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 1;
    Bare: False; AreaUnit: suLength; VolumeUnit: suLength; AreaPrecision: 2; VolumePrecision: 2;
    AnglePrecision: 1);
  MostPrecision = 6;

{ Whether everything is written the same way }
function SameUnits(const A, B: TSketchUnits): Boolean;
function LengthText(Value: Double): string; overload;
{ With "~ " before it when it is not the whole truth, as in SketchUp }
function LengthText(Value: Double; const Units: TSketchUnits): string; overload;
{ Without this sign, for tables }
function PlainLengthText(Value: Double; const Units: TSketchUnits): string;
{ Given in square and cubic millimeters. When the unit goes with the lengths, large ones of a
  model in millimeters are in meters. }
function AreaText(Value: Double; const Units: TSketchUnits): string;
function VolumeText(Value: Double; const Units: TSketchUnits): string;
{ Given in degrees, with "~ " as for a length }
function AngleText(Value: Double; const Units: TSketchUnits): string;
function NumberText(Value: Double; Digits: Integer): string;
{ Reads what was typed: lengths such as 1200, 1.2m or 5cm with commas between them, 12s for
  the sides of a circle, 3x or *3 for more copies, and /3 for copies in between. Feet and
  inches are 5' 3 1/2", 2ft or 8in, and yards 2yd. Returns False when it cannot be read. }
function ReadTyped(const Text: string; out Values: TTypedValues): Boolean; overload;
{ The same where a number without a unit has the one of a model }
function ReadTyped(const Text: string; const Units: TSketchUnits;
  out Values: TTypedValues): Boolean; overload;

implementation

const
  UnitSizes: array[TLengthUnit] of Double = (1, 10, 1000, 25.4, 304.8, 914.4);
  { With the space that is before them }
  UnitSigns: array[TLengthUnit] of string = (' mm', ' cm', ' m', '"', '''', ' yd');

function SameUnits(const A, B: TSketchUnits): Boolean;
begin
  Result := (A.Format = B.Format) and (A.LengthUnit = B.LengthUnit) and
    (A.Precision = B.Precision) and (A.Bare = B.Bare) and (A.AreaUnit = B.AreaUnit) and
    (A.VolumeUnit = B.VolumeUnit) and (A.AnglePrecision = B.AnglePrecision) and
    ((A.AreaUnit = suLength) or (A.AreaPrecision = B.AreaPrecision)) and
    ((A.VolumeUnit = suLength) or (A.VolumePrecision = B.VolumePrecision));
end;

function Dotted: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.ThousandSeparator := #0;
end;

function NumberText(Value: Double; Digits: Integer): string;
begin
  Result := FloatToStrF(Value, ffFixed, 15, Digits, Dotted);
  if Pos('.', Result) > 0 then
  begin
    while Result[Length(Result)] = '0' do
      SetLength(Result, Length(Result) - 1);
    if Result[Length(Result)] = '.' then
      SetLength(Result, Length(Result) - 1);
  end;
  if Result = '-0' then
    Result := '0';
end;

{ A half goes away from zero. What a half misses only because of how numbers are stored counts
  as one, too. }
function Rounded(Value: Double): Double;
begin
  Result := Int(Abs(Value) + 0.5 + 1e-7);
  if Value < 0 then Result := -Result;
end;

{ With all digits, also when they are zeros }
function DecimalText(Value: Double; Digits: Integer): string;
begin
  Value := Rounded(Value * IntPower(10, Digits)) / IntPower(10, Digits);
  { No minus before a zero }
  if Value = 0 then Value := 0;
  Result := FloatToStrF(Value, ffFixed, 15, Digits, Dotted);
end;

{ Inches such as 3 1/2. Parts is how many of the smallest ones are in an inch. }
function InchText(Value: Int64; Parts: Integer): string;
var
  Top: Int64;
begin
  Result := IntToStr(Value div Parts);
  Top := Value mod Parts;
  if Top = 0 then Exit;
  while not Odd(Top) do
  begin
    Top := Top div 2;
    Parts := Parts div 2;
  end;
  if Result = '0' then
    Result := ''
  else
    Result := Result + ' ';
  Result := Result + IntToStr(Top) + '/' + IntToStr(Parts);
end;

{ Off is how much was left out, in inches for feet and inches, and else in the unit. }
function RoundedText(Value: Double; const Units: TSketchUnits; out Off: Double): string;
var
  Sign: string;
  Parts: Integer;
  Count, Feet: Int64;
begin
  if Units.Format in [ufArchitectural, ufFractional] then
  begin
    Sign := '';
    Parts := 1 shl EnsureRange(Units.Precision, 0, MostPrecision);
    Count := Round(Rounded(Abs(Value) / 25.4 * Parts));
    Off := Abs(Abs(Value) / 25.4 - Count / Parts);
    if (Value < 0) and (Count > 0) then Sign := '-';
    if Units.Format = ufFractional then
    begin
      Result := Sign + InchText(Count, Parts);
      if not Units.Bare then Result := Result + '"';
      Exit;
    end;
    Feet := Count div (12 * Parts);
    Count := Count mod (12 * Parts);
    Result := Sign;
    if Feet > 0 then Result := Result + IntToStr(Feet) + '''';
    if (Feet > 0) and (Count > 0) then Result := Result + ' ';
    if (Count > 0) or (Feet = 0) then Result := Result + InchText(Count, Parts) + '"';
    Exit;
  end;
  if Units.Format = ufEngineering then
  begin
    Value := Value / UnitSizes[luFoot];
    Result := DecimalText(Value, Units.Precision);
    Off := Abs(Value - StrToFloat(Result, Dotted)) * 12;
    { Whole feet have no point. }
    if Frac(StrToFloat(Result, Dotted)) = 0 then
      Result := DecimalText(StrToFloat(Result, Dotted), 0);
    Result := Result + UnitSigns[luFoot];
    Exit;
  end;
  Value := Value / UnitSizes[Units.LengthUnit];
  Result := DecimalText(Value, Units.Precision);
  Off := Abs(Value - StrToFloat(Result, Dotted));
  if not Units.Bare then Result := Result + UnitSigns[Units.LengthUnit];
end;

function PlainLengthText(Value: Double; const Units: TSketchUnits): string;
var
  Off: Double;
begin
  Result := RoundedText(Value, Units, Off);
end;

function LengthText(Value: Double; const Units: TSketchUnits): string;
var
  Off: Double;
begin
  Result := RoundedText(Value, Units, Off);
  { SketchUp lets this much pass. }
  if Off > 0.0011 then Result := '~ ' + Result;
end;

function LengthText(Value: Double): string;
begin
  Result := LengthText(Value, Millimeters);
end;

{ Areas and volumes have the unit of a length as it is, without feet and inches together. }
function SpaceText(Value: Double; const Units: TSketchUnits; Power: Integer; Space: TSpaceUnit;
  Digits: Integer): string;
const
  Names: array[TLengthUnit] of string = ('mm', 'cm', 'm', 'in', 'ft', 'yd');
  Signs: array[2..3] of string = ('²', '³');
  { From here on millimeters are too small. }
  Large: array[2..3] of Double = (1e4, 1e6);
var
  Used: TLengthUnit;
begin
  if Space <> suLength then
    Used := TLengthUnit(Ord(Space) - 1)
  else
    Used := Units.LengthUnit;
  { As in SketchUp, these have no choice. }
  if Units.Format <> ufDecimal then Used := luFoot;
  if (Units.Format = ufFractional) or (Units.Format = ufArchitectural) and
    (Abs(Value) < IntPower(UnitSizes[luFoot], Power) * (1 - 1e-9)) then Used := luInch;
  if Space = suLength then
  begin
    if (Used = luMillimeter) and (Abs(Value) >= Large[Power]) then Used := luMeter;
    Digits := 3;
    if Used = luMillimeter then Digits := 1;
  end;
  Result := NumberText(Value / IntPower(UnitSizes[Used], Power), Digits) + ' ' + Names[Used] +
    Signs[Power];
end;

function AreaText(Value: Double; const Units: TSketchUnits): string;
begin
  Result := SpaceText(Value, Units, 2, Units.AreaUnit, Units.AreaPrecision);
end;

function VolumeText(Value: Double; const Units: TSketchUnits): string;
begin
  Result := SpaceText(Value, Units, 3, Units.VolumeUnit, Units.VolumePrecision);
end;

function AngleText(Value: Double; const Units: TSketchUnits): string;
begin
  Result := DecimalText(Value, Units.AnglePrecision);
  if Abs(Value - StrToFloat(Result, Dotted)) > 1e-5 then Result := '~ ' + Result;
  Result := Result + '°';
end;

{ A number, a fraction such as 1/2, or both with a space between them }
function ReadNumber(Text: string; out Value: Double): Boolean;
var
  Place, Top, Under: Integer;
  Whole: Double;
begin
  Text := Trim(Text);
  Place := Pos('/', Text);
  if Place = 0 then
    Exit(TryStrToFloat(Text, Value, Dotted));
  Value := 0;
  if not TryStrToInt(Copy(Text, Place + 1, MaxInt), Under) or (Under < 1) then Exit(False);
  Text := Copy(Text, 1, Place - 1);
  Whole := 0;
  Place := Pos(' ', Text);
  if (Place > 0) and not TryStrToFloat(Copy(Text, 1, Place - 1), Whole, Dotted) then
    Exit(False);
  if not TryStrToInt(Trim(Copy(Text, Place + 1, MaxInt)), Top) or (Top < 0) and
    (Place > 0) then Exit(False);
  if (Whole < 0) or (Copy(Text, 1, 1) = '-') and (Place > 0) then
    Value := Whole - Top / Under
  else
    Value := Whole + Top / Under;
  Result := True;
end;

{ Feet and inches: 5', 5' 3", 5'3 1/2 or 3 1/2" }
function ReadFeet(Text: string; out Value: Double): Boolean;
var
  Place: Integer;
  Inches: Double;
  IsNegative: Boolean;
begin
  Value := 0;
  Inches := 0;
  if (Text <> '') and (Text[Length(Text)] = '"') then SetLength(Text, Length(Text) - 1);
  Place := Pos('''', Text);
  if Place = 0 then
  begin
    Result := ReadNumber(Text, Inches);
    Value := Inches * 25.4;
    Exit;
  end;
  if not ReadNumber(Copy(Text, 1, Place - 1), Value) then Exit(False);
  IsNegative := Copy(Trim(Text), 1, 1) = '-';
  Text := Trim(Copy(Text, Place + 1, MaxInt));
  if (Text <> '') and (not ReadNumber(Text, Inches) or (Inches < 0)) then Exit(False);
  if IsNegative then Inches := -Inches;
  Value := Value * 304.8 + Inches * 25.4;
  Result := True;
end;

function ReadOne(Text: string; const Units: TSketchUnits; out Value: TTypedValue): Boolean;
var
  Factor: Double;

  function Ends(const Tail: string): Boolean;
  begin
    Result := (Length(Text) > Length(Tail)) and
      (Copy(Text, Length(Text) - Length(Tail) + 1, Length(Tail)) = Tail);
    if Result then
      Text := Trim(Copy(Text, 1, Length(Text) - Length(Tail)));
  end;

begin
  Text := LowerCase(Trim(Text));
  { As LengthText writes it }
  if Copy(Text, 1, 1) = '~' then Text := Trim(Copy(Text, 2, MaxInt));
  Value.Kind := tkLength;
  Value.Value := 0;
  Value.Plain := 0;
  Factor := UnitSizes[Units.LengthUnit];
  if Units.Format in [ufArchitectural, ufFractional] then Factor := UnitSizes[luInch];
  if Units.Format = ufEngineering then Factor := UnitSizes[luFoot];
  if (Text <> '') and (Text[1] in ['/', '*']) then
  begin
    if Text[1] = '/' then
      Value.Kind := tkParts
    else
      Value.Kind := tkCopies;
    Delete(Text, 1, 1);
  end
  else if (Pos('"', Text) > 0) or (Pos('''', Text) > 0) then
  begin
    Result := ReadFeet(Text, Value.Value) and (Abs(Value.Value) < 1e9);
    Value.Plain := Value.Value;
    Exit;
  end
  else if Ends('mm') then
    Factor := 1
  else if Ends('cm') then
    Factor := 10
  else if Ends('m') then
    Factor := 1000
  else if Ends('in') then
    Factor := UnitSizes[luInch]
  else if Ends('ft') then
    Factor := UnitSizes[luFoot]
  else if Ends('yd') then
    Factor := UnitSizes[luYard]
  else if Ends('s') then
    Value.Kind := tkSides
  else if Ends('x') then
    Value.Kind := tkCopies;
  if Value.Kind <> tkLength then Factor := 1;
  Result := ReadNumber(Text, Value.Value) and not IsNan(Value.Value) and
    (Abs(Value.Value) < 1e9);
  Value.Plain := Value.Value;
  Value.Value := Value.Value * Factor;
  if Value.Kind in [tkSides, tkCopies, tkParts] then
    Result := Result and (Value.Value >= 1) and (Value.Value <= 999) and
      (Frac(Value.Value) = 0);
end;

function ReadTyped(const Text: string; out Values: TTypedValues): Boolean;
begin
  Result := ReadTyped(Text, Millimeters, Values);
end;

function ReadTyped(const Text: string; const Units: TSketchUnits;
  out Values: TTypedValues): Boolean;
var
  Rest, Part: string;
  Place: Integer;
begin
  Values := nil;
  Rest := Text;
  repeat
    Place := Pos(',', Rest);
    if Place = 0 then
      Place := Length(Rest) + 1;
    Part := Trim(Copy(Rest, 1, Place - 1));
    Delete(Rest, 1, Place);
    SetLength(Values, Length(Values) + 1);
    { One of two lengths can be left out, and stays as it is. }
    if Part = '' then
    begin
      Values[High(Values)].Kind := tkNone;
      Values[High(Values)].Value := 0;
      Values[High(Values)].Plain := 0;
    end
    else if not ReadOne(Part, Units, Values[High(Values)]) then
      Exit(False);
  until Rest = '';
  Result := Trim(Text) <> '';
end;

end.
