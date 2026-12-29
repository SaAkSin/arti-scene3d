{ What the units that write files have in common. }
unit Scene3D.Sketch.Files;

{$mode delphi}{$H+}

interface

uses
  {$ifdef WINDOWS}Windows,{$endif} SysUtils;

{ Gives a file another name, and takes the place of one that has it already. Other programs see
  either the old file or the new one. RenameFile alone does that everywhere but on Windows,
  where it fails when there is such a file. }
function MoveOver(const Source, Target: string): Boolean;

implementation

function MoveOver(const Source, Target: string): Boolean;
begin
{$ifdef WINDOWS}
  Result := MoveFileExW(PWideChar(UTF8Decode(Source)), PWideChar(UTF8Decode(Target)),
    MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH);
{$else}
  Result := RenameFile(Source, Target);
{$endif}
end;

end.
