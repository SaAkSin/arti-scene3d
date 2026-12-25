{ Puts the components on the palette of the IDE. Programs do not use this unit. }
unit Scene3DReg;

interface

procedure Register;

implementation

uses
  Classes, Scene3D.View;

procedure Register;
begin
  RegisterComponents('3D', [TSceneView]);
end;

end.
