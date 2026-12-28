{ Several models that are open in one TSketchModeler, of which one is shown. The others wait
  with their camera and with all that can be undone. }
unit Scene3D.Sketch.Documents;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Scene3D.View, Scene3D.Sketch.Look, Scene3D.Sketch.Model,
  Scene3D.Sketch.Modeler, Scene3D.Sketch.Tour;

type
  TSketchDocuments = class;

  { One of them. TSketchDocuments makes and frees it. }
  TSketchDocument = class
  private
    FOwner: TSketchDocuments;
    { What waits, or nil for the one that is shown }
    FMemory: TSketchMemory;
    FCameras: TSceneCameras;
    FSaved: Integer;
    FScene: Integer;
    FFileName: string;
    FIsForeign: Boolean;
    FNumber: Integer;
    FData: TObject;
    procedure SetFileName(const Value: string);
  public
    constructor Create(Owner: TSketchDocuments);
    destructor Destroy; override;
    { The name of the file without its folder and extension, or how a new one is called }
    function Title: string;
    { Whether it is another one than at the last MarkSaved }
    function HasChanges: Boolean;
    { It is as in its file. The program calls this after it has read or written it. }
    procedure MarkSaved;
    { It is not in any file as it is now, such as one that was found after a crash. }
    procedure MarkChanged;
    { Another number for each state of its model }
    function Change: Integer;
    { Puts what it is now into another model, with its camera }
    procedure CopyTo(Model: TSketchModel);
    { New, without a file, and nothing was done with it }
    function IsBlank: Boolean;
    { Empty as long as there is no file }
    property FileName: string read FFileName write SetFileName;
    { For the program: the file belongs to another one, and is not written. }
    property IsForeign: Boolean read FIsForeign write FIsForeign;
    { No other one gets the same as long as the program runs. }
    property Number: Integer read FNumber;
    { For the program, which also frees it }
    property Data: TObject read FData write FData;
  end;

  { There always is at least one. Without a Modeler nothing can be shown. }
  TSketchDocuments = class(TComponent)
  private
    FModeler: TSketchModeler;
    FTour: TSketchTour;
    FItems: TList;
    FIndex: Integer;
    FNewTitle: string;
    FOnChange, FOnShow: TNotifyEvent;
    procedure Changed;
    { An empty one behind the one that is shown, which it takes the place of }
    procedure Insert;
    function GetCount: Integer;
    function GetCurrent: TSketchDocument;
    function GetItem(Index: Integer): TSketchDocument;
    function IsNewTitleStored: Boolean;
    procedure SetIndex(Value: Integer);
    procedure SetModeler(Value: TSketchModeler);
    procedure SetTour(Value: TSketchTour);
    procedure Swap(Index: Integer);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { An empty one behind the one that is shown, which it takes the place of }
    function Add: TSketchDocument;
    { Without asking whether to save. The one beside it is shown then, or an empty one when it
      was the last. }
    procedure Close(Index: Integer);
    { Changes only the order }
    procedure Move(FromIndex, ToIndex: Integer);
    { The one with this file, or -1 }
    function IndexOfFile(const FileName: string): Integer;
    { Shows the next one, and after the last one the first, or back }
    procedure ShowNext(Back: Boolean = False);
    { Tells OnChange that a name or something else about the documents is different now }
    procedure Update;
    property Count: Integer read GetCount;
    property Items[Index: Integer]: TSketchDocument read GetItem; default;
    { The one that is shown, from 0 }
    property Index: Integer read FIndex write SetIndex;
    property Current: TSketchDocument read GetCurrent;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    { Each document has its own current scene there. }
    property Tour: TSketchTour read FTour write SetTour;
    { For those without a file }
    property NewTitle: string read FNewTitle write FNewTitle stored IsNewTitleStored;
    { There are others, or they have another order or name }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { Another one is shown. }
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
  end;

implementation

const
  UsualTitle = '제목 없음';

var
  LastNumber: Integer = 0;

{ TSketchDocument }

constructor TSketchDocument.Create(Owner: TSketchDocuments);
begin
  inherited Create;
  FOwner := Owner;
  Inc(LastNumber);
  FNumber := LastNumber;
end;

destructor TSketchDocument.Destroy;
begin
  FMemory.Free;
  FCameras.Free;
  inherited Destroy;
end;

function TSketchDocument.Title: string;
begin
  Result := ChangeFileExt(ExtractFileName(FFileName), '');
  if Result = '' then Result := FOwner.NewTitle;
end;

function TSketchDocument.Change: Integer;
begin
  Result := FSaved;
  if FMemory <> nil then
    Result := FMemory.Change
  else if FOwner.Modeler <> nil then
    Result := FOwner.Modeler.Model.Changes;
end;

function TSketchDocument.HasChanges: Boolean;
begin
  Result := Change <> FSaved;
end;

procedure TSketchDocument.MarkSaved;
begin
  FSaved := Change;
end;

procedure TSketchDocument.MarkChanged;
begin
  FSaved := -1;
end;

procedure TSketchDocument.CopyTo(Model: TSketchModel);
begin
  if FMemory <> nil then
  begin
    Model.Assign(FMemory.Copy);
    if FCameras.Camera <> nil then Model.SetCamera(TakeCamera(FCameras.Camera));
  end
  else if FOwner.Modeler <> nil then
  begin
    Model.Assign(FOwner.Modeler.Model.Copy);
    Model.SetCamera(TakeCamera(FOwner.Modeler.Camera));
  end;
end;

function TSketchDocument.IsBlank: Boolean;
begin
  Result := (FFileName = '') and not HasChanges;
end;

procedure TSketchDocument.SetFileName(const Value: string);
begin
  if Value = FFileName then Exit;
  FFileName := Value;
  FOwner.Changed;
end;

{ TSketchDocuments }

constructor TSketchDocuments.Create(AOwner: TComponent);
var
  First: TSketchDocument;
begin
  inherited Create(AOwner);
  FNewTitle := UsualTitle;
  FItems := TList.Create;
  First := TSketchDocument.Create(Self);
  FItems.Add(First);
end;

destructor TSketchDocuments.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    TObject(FItems[I]).Free;
  FItems.Free;
  inherited Destroy;
end;

procedure TSketchDocuments.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FModeler then FModeler := nil;
  if AComponent = FTour then FTour := nil;
end;

procedure TSketchDocuments.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  if FModeler = nil then Exit;
  FModeler.FreeNotification(Self);
  Current.MarkSaved;
end;

procedure TSketchDocuments.SetTour(Value: TSketchTour);
begin
  if Value = FTour then Exit;
  if FTour <> nil then FTour.RemoveFreeNotification(Self);
  FTour := Value;
  if FTour <> nil then FTour.FreeNotification(Self);
end;

function TSketchDocuments.IsNewTitleStored: Boolean;
begin
  Result := FNewTitle <> UsualTitle;
end;

procedure TSketchDocuments.Changed;
begin
  if Assigned(FOnChange) and not (csDestroying in ComponentState) then FOnChange(Self);
end;

procedure TSketchDocuments.Update;
begin
  Changed;
end;

function TSketchDocuments.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TSketchDocuments.GetItem(Index: Integer): TSketchDocument;
begin
  Result := TSketchDocument(FItems[Index]);
end;

function TSketchDocuments.GetCurrent: TSketchDocument;
begin
  Result := GetItem(FIndex);
end;

{ Shows another one, without a word to the program }
procedure TSketchDocuments.Swap(Index: Integer);
var
  Old, New: TSketchDocument;
begin
  Old := Current;
  New := GetItem(Index);
  if FTour <> nil then
  begin
    FTour.Finish;
    Old.FScene := FTour.Current;
  end;
  { What was there goes into what the new one waited in. }
  FModeler.Exchange(New.FMemory, New.FCameras);
  Old.FMemory := New.FMemory;
  Old.FCameras := New.FCameras;
  New.FMemory := nil;
  New.FCameras := nil;
  FIndex := Index;
  if FTour <> nil then FTour.Current := New.FScene;
end;

procedure TSketchDocuments.SetIndex(Value: Integer);
begin
  if (Value = FIndex) or (Value < 0) or (Value >= Count) or (FModeler = nil) then Exit;
  Swap(Value);
  Changed;
  if Assigned(FOnShow) then FOnShow(Self);
end;

procedure TSketchDocuments.Insert;
var
  Fresh: TSketchDocument;
begin
  Fresh := TSketchDocument.Create(Self);
  Fresh.FMemory := TSketchMemory.Create;
  Fresh.FCameras := TSceneCameras.Create;
  FItems.Insert(FIndex + 1, Fresh);
  Swap(FIndex + 1);
  FModeler.HomeView;
  FModeler.ForgetCameras;
  Fresh.MarkSaved;
end;

function TSketchDocuments.Add: TSketchDocument;
begin
  Result := nil;
  if FModeler = nil then Exit;
  Insert;
  Result := Current;
  Changed;
  if Assigned(FOnShow) then FOnShow(Self);
end;

procedure TSketchDocuments.Close(Index: Integer);
var
  Shown: Boolean;
begin
  if (Index < 0) or (Index >= Count) or (FModeler = nil) then Exit;
  Shown := Index = FIndex;
  if Count = 1 then Insert;
  if Index = FIndex then
    if Index = Count - 1 then
      Swap(Index - 1)
    else
      Swap(Index + 1);
  GetItem(Index).Free;
  FItems.Delete(Index);
  if FIndex > Index then Dec(FIndex);
  Changed;
  if Shown and Assigned(FOnShow) then FOnShow(Self);
end;

procedure TSketchDocuments.Move(FromIndex, ToIndex: Integer);
var
  Shown: Pointer;
begin
  if (FromIndex = ToIndex) or (FromIndex < 0) or (FromIndex >= Count) or (ToIndex < 0) or
    (ToIndex >= Count) then Exit;
  Shown := FItems[FIndex];
  FItems.Move(FromIndex, ToIndex);
  FIndex := FItems.IndexOf(Shown);
  Changed;
end;

function TSketchDocuments.IndexOfFile(const FileName: string): Integer;
begin
  for Result := 0 to Count - 1 do
    if (GetItem(Result).FileName <> '') and
      SameFileName(ExpandFileName(GetItem(Result).FileName), ExpandFileName(FileName)) then
      Exit;
  Result := -1;
end;

procedure TSketchDocuments.ShowNext(Back: Boolean);
begin
  if Back then
    Index := (FIndex + Count - 1) mod Count
  else
    Index := (FIndex + 1) mod Count;
end;

end.
