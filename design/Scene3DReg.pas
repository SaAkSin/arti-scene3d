{ Puts the components on the palette of the IDE. Programs do not use this unit. }
unit Scene3DReg;

interface

procedure Register;

implementation

{$R Scene3DReg.dcr}

uses
  Classes, Scene3D.View, Scene3D.Sketch.Modeler, Scene3D.Sketch.Print;

procedure Register;
begin
  RegisterComponents('3D', [TSceneView, TSketchModeler, TSketchPrinter]);
end;

end.
