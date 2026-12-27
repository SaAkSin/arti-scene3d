{ A list of hatches with a sample of each one: none, those in the model, and then those that one
  can take, which are the usual ones and what came from files. What is chosen can be given to
  what is selected, to a material or to the style. }
unit Scene3D.Sketch.HatchList;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, Vcl.Graphics, Vcl.Controls, Vcl.StdCtrls,
  Scene3D.Sketch.Look, Scene3D.Sketch.Hatch, Scene3D.Sketch.HatchFiles, Scene3D.Sketch.Model,
  Scene3D.Sketch.Editor, Scene3D.Sketch.Modeler;

type
  { The program calls UpdateHatches when the model has changed. }
  TSketchHatchList = class(TCustomListBox)
  private
    FEditor: TSketchEditor;
    FModeler: TSketchModeler;
    { The usual ones, and those from files before them }
    FLibrary: TSketchHatches;
    { From the second row on: NumInModel of the model, and then the others }
    FHatches: TSketchHatches;
    FNumInModel: Integer;
    FSamples: array of TBitmap;
    function GetChosen: TSketchHatches;
    procedure SetChosen(const Value: TSketchHatches);
    procedure SetModeler(Value: TSketchModeler);
    procedure FreeSamples;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { What is chosen stays so, also when it has another row now. }
    procedure UpdateHatches;
    { Puts what is in a .pat, .skh, .png or .jpg file into the list and chooses the first one.
      Raises ESketchError when it cannot be read. }
    procedure AddFile(const FileName: string);
    { Each of these is one step for Undo, except for the style, which is no step. False when
      nothing is selected that can have a hatch }
    function GiveSelected: Boolean;
    procedure GiveMaterial(Index: Integer);
    procedure GiveStyle;
    { Changes the chosen one wherever the model has it. When the model does not have it, the new
      one is in the list beside it. }
    procedure ChangeChosen(const Value: TSketchHatch);
    { Nil in the first row }
    property Chosen: TSketchHatches read GetChosen write SetChosen;
    property NumInModel: Integer read FNumInModel;
    { For programs without a TSketchModeler }
    property Editor: TSketchEditor read FEditor write FEditor;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    property Align;
    property Anchors;
    property BorderStyle;
    property Color default clWindow;
    property Enabled;
    property Font;
    property ItemHeight default 28;
    property ParentColor default False;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
  end;

implementation

const
  SampleWidth = 44;
  SampleGap = 4;
  NoHatch = '해치 없음';

constructor TSketchHatchList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ItemHeight := 28;
  FLibrary := UsualHatches;
  UpdateHatches;
  ItemIndex := 0;
end;

destructor TSketchHatchList.Destroy;
begin
  FreeSamples;
  inherited Destroy;
end;

procedure TSketchHatchList.FreeSamples;
var
  I: Integer;
begin
  for I := 0 to High(FSamples) do
    FSamples[I].Free;
  FSamples := nil;
end;

procedure TSketchHatchList.SetModeler(Value: TSketchModeler);
begin
  if FModeler = Value then Exit;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  FEditor := nil;
  if FModeler <> nil then
  begin
    FModeler.FreeNotification(Self);
    FEditor := FModeler.Editor;
  end;
  UpdateHatches;
end;

procedure TSketchHatchList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then
  begin
    FModeler := nil;
    FEditor := nil;
  end;
end;

function TSketchHatchList.GetChosen: TSketchHatches;
begin
  Result := nil;
  if InRange(ItemIndex, 1, Length(FHatches)) then Result := [FHatches[ItemIndex - 1]];
end;

procedure TSketchHatchList.SetChosen(const Value: TSketchHatches);
var
  I: Integer;
begin
  ItemIndex := 0;
  if Value = nil then Exit;
  for I := 0 to High(FHatches) do
    if SameHatch(FHatches[I], Value[0]) then
    begin
      ItemIndex := I + 1;
      Exit;
    end;
end;

procedure TSketchHatchList.UpdateHatches;
var
  Fresh, Old: TSketchHatches;
  I, J, Number: Integer;
  IsThere: Boolean;
begin
  Fresh := nil;
  if FEditor <> nil then Fresh := FEditor.Model.Hatches;
  Number := Length(Fresh);
  for I := 0 to High(FLibrary) do
  begin
    IsThere := False;
    for J := 0 to Number - 1 do
      IsThere := IsThere or SameHatch(FLibrary[I], Fresh[J]);
    if not IsThere then Fresh := Fresh + [FLibrary[I]];
  end;
  if (Number = FNumInModel) and (Items.Count = Length(Fresh) + 1) and
    SameHatches(Fresh, FHatches) then Exit;
  Old := Chosen;
  FHatches := Fresh;
  FNumInModel := Number;
  FreeSamples;
  Items.BeginUpdate;
  try
    Items.Clear;
    Items.Add(NoHatch);
    for I := 0 to High(FHatches) do
      Items.Add(FHatches[I].Name);
  finally
    Items.EndUpdate;
  end;
  Chosen := Old;
  Invalidate;
end;

procedure TSketchHatchList.AddFile(const FileName: string);
var
  New: TSketchHatches;
begin
  New := ReadHatches(FileName);
  FLibrary := New + FLibrary;
  UpdateHatches;
  Chosen := New;
end;

function TSketchHatchList.GiveSelected: Boolean;
var
  Old: TSketchHatches;
begin
  Result := (FEditor <> nil) and FEditor.Model.FindHatch(Old);
  if not Result then Exit;
  FEditor.BeginStep;
  try
    FEditor.Model.HatchSelected(Chosen);
  finally
    FEditor.EndStep;
  end;
  UpdateHatches;
end;

procedure TSketchHatchList.GiveMaterial(Index: Integer);
var
  Material: TSketchMaterial;
begin
  if (FEditor = nil) or not InRange(Index, 1, FEditor.Model.NumMaterials) then Exit;
  Material := FEditor.Model.Materials[Index];
  Material.Hatch := Chosen;
  FEditor.BeginStep;
  try
    FEditor.Model.ChangeMaterial(Index, Material);
  finally
    FEditor.EndStep;
  end;
  UpdateHatches;
end;

procedure TSketchHatchList.GiveStyle;
var
  Style: TSketchStyle;
begin
  if FEditor = nil then Exit;
  Style := FEditor.Model.Style;
  Style.Hatch := Chosen;
  { Without a hatch the last color stays. }
  if Style.Hatch <> nil then Style.CutColor := Style.Hatch[0].Color;
  FEditor.SetStyle(Style);
  UpdateHatches;
end;

procedure TSketchHatchList.ChangeChosen(const Value: TSketchHatch);
var
  Old: TSketchHatches;
begin
  Old := Chosen;
  if (Old = nil) or SameHatch(Old[0], Value) then Exit;
  if ItemIndex <= FNumInModel then
  begin
    FEditor.BeginStep;
    try
      FEditor.Model.ReplaceHatch(Old[0], Value);
    finally
      FEditor.EndStep;
    end;
    FEditor.FollowStyle;
  end
  else
    FLibrary := [Value] + FLibrary;
  UpdateHatches;
  Chosen := [Value];
end;

procedure TSketchHatchList.PaintRow(Index: Integer; const R: TRect; IsSelected: Boolean);
var
  Row, Box: TRect;
begin
  Row := R;
  Box := Rect(R.Left + SampleGap, R.Top + 3, R.Left + SampleGap + SampleWidth, R.Bottom - 3);
  Row.Left := Box.Right + SampleGap;
  Canvas.Brush.Style := bsClear;
  inherited PaintRow(Index, Row, IsSelected);
  Canvas.Pen.Color := clBtnShadow;
  Canvas.Pen.Width := 1;
  if Index = 0 then
  begin
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := clWhite;
    Canvas.Rectangle(Box.Left, Box.Top, Box.Right, Box.Bottom);
    Canvas.MoveTo(Box.Left, Box.Bottom - 1);
    Canvas.LineTo(Box.Right - 1, Box.Top);
  end
  else if Index <= Length(FHatches) then
  begin
    if FSamples = nil then SetLength(FSamples, Length(FHatches));
    if FSamples[Index - 1] = nil then
    begin
      FSamples[Index - 1] := TBitmap.Create;
      { Fine enough for a screen with twice the pixels }
      DrawHatch(FHatches[Index - 1], FSamples[Index - 1], (Box.Width - 2) * 2,
        (Box.Height - 2) * 2);
    end;
    Canvas.Brush.Style := bsClear;
    Canvas.Rectangle(Box.Left, Box.Top, Box.Right, Box.Bottom);
    Canvas.StretchDraw(Rect(Box.Left + 1, Box.Top + 1, Box.Right - 1, Box.Bottom - 1),
      FSamples[Index - 1]);
  end;
  { Between those in the model and the others }
  if (Index = FNumInModel) and (Index < Items.Count - 1) then
  begin
    Canvas.MoveTo(R.Left, R.Bottom - 1);
    Canvas.LineTo(R.Right, R.Bottom - 1);
  end;
end;

end.
