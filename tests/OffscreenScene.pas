{ Lets the VCL without a screen draw scenes, with the library OSMesa. For tests, also those
  of programs that use this package. }
unit OffscreenScene;

{$mode delphi}{$H+}

interface

{ Returns False when there is no OSMesa, and then nothing is drawn. }
function StartOffscreenScenes: Boolean;

implementation

uses
  SysUtils, Math, dynlibs, Vcl.Backend.Headless, Scene3D.Painter;

var
  MesaCreate: function(Attributes: PInteger; Share: Pointer): Pointer; cdecl;
  MesaMakeCurrent: function(Context, Buffer: Pointer; Kind: Cardinal; W, H: Integer): Byte; cdecl;
  MesaGetProc: function(Name: PAnsiChar): Pointer; cdecl;
  MesaContext: Pointer;
  MesaBuffer: array of LongWord;

function MesaScene(Width, Height: Integer): Boolean;
begin
  if Length(MesaBuffer) < Width * Height then
    SetLength(MesaBuffer, Width * Height);
  Result := MesaMakeCurrent(MesaContext, @MesaBuffer[0], $1401, Width, Height) <> 0;
end;

function StartOffscreenScenes: Boolean;
const
  { RGBA, a depth buffer of 24 bits, and the core profile of version 3.3 }
  Attributes: array[0..10] of Integer = ($22, $1908, $30, 24, $33, $34, $36, 3, $37, 3, 0);
var
  Handle: TLibHandle;
begin
  Handle := LoadLibrary('libOSMesa.so.8');
  if Handle = NilHandle then Exit(False);
  @MesaCreate := GetProcedureAddress(Handle, 'OSMesaCreateContextAttribs');
  @MesaMakeCurrent := GetProcedureAddress(Handle, 'OSMesaMakeCurrent');
  @MesaGetProc := GetProcedureAddress(Handle, 'OSMesaGetProcAddress');
  if not Assigned(MesaCreate) then Exit(False);
  { As on macOS, where the VCL does the same }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow,
    exPrecision]);
  MesaContext := MesaCreate(@Attributes[0], nil);
  Result := MesaContext <> nil;
  if not Result then Exit;
  @SceneFunctionFinder := @MesaGetProc;
  HeadlessScene := MesaScene;
end;

end.
