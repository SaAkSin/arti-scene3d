{ Puts the components on the palette of the IDE. Programs do not use this unit. }
unit Scene3DReg;

interface

procedure Register;

implementation

{$R Scene3DReg.dcr}

uses
  Classes, Scene3D.View, Scene3D.Sketch.Modeler, Scene3D.Sketch.Print,
  Scene3D.Sketch.TagList, Scene3D.Sketch.Tour, Scene3D.Sketch.Film,
  Scene3D.Sketch.PhotoMatch, Scene3D.Sketch.Report, Scene3D.Sketch.Templates,
  Scene3D.Sketch.HatchList, Scene3D.Sketch.Documents, Scene3D.Sketch.DocumentTabs,
  Scene3D.Sketch.Outline, Scene3D.Sketch.PartList, Scene3D.Sketch.Autosave;

procedure Register;
begin
  RegisterComponents('3D', [TSceneView, TSketchModeler, TSketchPrinter, TSketchTagList,
    TSketchTour, TSketchFilm, TSketchPhotoMatch, TSketchReport, TSketchTemplates,
    TSketchHatchList, TSketchDocuments, TSketchDocumentTabs, TSketchOutline,
    TSketchPartList, TSketchAutosave]);
end;

end.
