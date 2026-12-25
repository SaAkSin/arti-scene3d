{ Lengths and angles as the user reads and types them. Lengths are in millimeters inside. }
unit Scene3D.Sketch.Units;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math;

type
  TTypedKind = (tkNone, tkLength, tkFactor, tkSides, tkCopies, tkParts);

  TTypedValue = record
    Kind: TTypedKind;
    Value: Double;
  end;
  TTypedValues = array of TTypedValue;

function LengthText(Value: Double): string;
function NumberText(Value: Double; Digits: Integer): string;
{ Reads what was typed: lengths such as 1200, 1.2m or 5cm with commas between them, 12s for
  the sides of a circle, 3x or *3 for more copies, and /3 for copies in between.
  Returns False when it cannot be read. }
function ReadTyped(const Text: string; out Values: TTypedValues): Boolean;

implementation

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

function LengthText(Value: Double): string;
begin
  Result := NumberText(Value, 1) + 'mm';
end;

function ReadOne(Text: string; out Value: TTypedValue): Boolean;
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
  Value.Kind := tkLength;
  Value.Value := 0;
  Factor := 1;
  if (Text <> '') and (Text[1] in ['/', '*']) then
  begin
    if Text[1] = '/' then
      Value.Kind := tkParts
    else
      Value.Kind := tkCopies;
    Delete(Text, 1, 1);
  end
  else if Ends('mm') then
  else if Ends('cm') then
    Factor := 10
  else if Ends('m') then
    Factor := 1000
  else if Ends('s') then
    Value.Kind := tkSides
  else if Ends('x') then
    Value.Kind := tkCopies;
  Result := TryStrToFloat(Text, Value.Value, Dotted) and not IsNan(Value.Value) and
    (Abs(Value.Value) < 1e9);
  Value.Value := Value.Value * Factor;
  if Value.Kind in [tkSides, tkCopies, tkParts] then
    Result := Result and (Value.Value >= 1) and (Value.Value <= 999) and
      (Frac(Value.Value) = 0);
end;

function ReadTyped(const Text: string; out Values: TTypedValues): Boolean;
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
    end
    else if not ReadOne(Part, Values[High(Values)]) then
      Exit(False);
  until Rest = '';
  Result := Trim(Text) <> '';
end;

end.
