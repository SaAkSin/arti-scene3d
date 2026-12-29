{ Keeps copies of models that are not saved, for the case that the program ends without asking.
  The next time they are found and can be opened again. The files of the user are never
  touched. }
unit Scene3D.Sketch.Autosave;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, DateUtils, IniFiles, Generics.Collections, Vcl.ExtCtrls,
  Scene3D.Sketch.Model, Scene3D.Sketch.Storage, Scene3D.Sketch.Documents;

type
  { A copy that was left behind }
  TLeftSketch = record
    { The copy }
    FileName: string;
    { What it is a copy of, or empty when that was never saved, and how it was called }
    Original, Title: string;
    { See TSketchDocument.IsForeign }
    IsForeign: Boolean;
    { When the copy was made }
    Time: TDateTime;
  end;
  TLeftSketches = array of TLeftSketch;

  { Each running program has a folder of its own in Folder. It holds a locked file, so that one
    program does not take the copies of another for lost ones. }
  TSketchAutosave = class(TComponent)
  private type
    TKept = record
      { The state that was copied }
      Change: Integer;
      Title, Original: string;
    end;
  private
    FDocuments: TSketchDocuments;
    FFolder: string;
    FMinutes: Integer;
    FActive: Boolean;
    FTimer: TTimer;
    FLock: TFileStream;
    { The folder of this program, or empty before the first copy }
    FOwn: string;
    { By the number of the document }
    FKept: TDictionary<Integer, TKept>;
    FDue: TDateTime;
    { What was there at the last look, to wait for a moment when nothing happens }
    FRevision: Integer;
    FLastSaved: TDateTime;
    FOnError: TNotifyEvent;
    FError: string;
    procedure Drop(Number: Integer);
    function FileOf(Number: Integer): string;
    procedure MakeOwnFolder;
    procedure SetActive(Value: Boolean);
    procedure SetDocuments(Value: TSketchDocuments);
    procedure SetFolder(const Value: string);
    procedure SetMinutes(Value: Integer);
    procedure Tick(Sender: TObject);
    procedure Wait;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    { Ends it as Finish }
    destructor Destroy; override;
    { Copies all models that are not saved and have changed since their last copy, and removes
      the copies of the others. False when one could not be written, which Error tells, or while
      a change is not finished. }
    function SaveNow: Boolean;
    { The program ends as it should, and nothing has to be kept. }
    procedure Finish;
    { What programs left behind that do not run any more, the latest first }
    function Leftovers: TLeftSketches;
    { Opens it as a document that is not saved. The copy goes when there is another one.
      Raises ESketchError when it cannot be read. }
    procedure Recover(const Left: TLeftSketch);
    procedure Discard(const Left: TLeftSketch);
    { When the last copy was written, or 0 }
    property LastSaved: TDateTime read FLastSaved;
    property Error: string read FError;
  published
    property Documents: TSketchDocuments read FDocuments write SetDocuments;
    { Where the copies are. It is made when it is needed. }
    property Folder: string read FFolder write SetFolder;
    { How long it waits from one time to the next }
    property Minutes: Integer read FMinutes write SetMinutes default 5;
    property Active: Boolean read FActive write SetActive default False;
    { A copy could not be written, which is tried again the next time. }
    property OnError: TNotifyEvent read FOnError write FOnError;
  end;

{ Copies a file to one beside it with ~ after its name, before it is written again. Nothing
  happens when there is none. False when it does not work. }
function KeepBackup(const FileName: string): Boolean;
function BackupName(const FileName: string): string;

implementation

uses
  Scene3D.Sketch.Files;

const
  LockName = 'lock';
  InfoExt = '.ini';
  { In milliseconds. It saves when nothing has happened from one time to the next, but does not
    wait longer than MaxWait, in seconds. }
  TickTime = 4000;
  MaxWait = 60;

function BackupName(const FileName: string): string;
begin
  Result := ChangeFileExt(FileName, '') + '~' + ExtractFileExt(FileName);
end;

procedure CopyWhole(const Source, Target: string);
var
  Input, Output: TFileStream;
begin
  Input := TFileStream.Create(Source, fmOpenRead or fmShareDenyNone);
  try
    Output := TFileStream.Create(Target, fmCreate);
    try
      Output.CopyFrom(Input, 0);
    finally
      Output.Free;
    end;
  finally
    Input.Free;
  end;
end;

function KeepBackup(const FileName: string): Boolean;
begin
  Result := True;
  if not FileExists(FileName) then Exit;
  try
    CopyWhole(FileName, BackupName(FileName) + '.new');
    Result := MoveOver(BackupName(FileName) + '.new', BackupName(FileName));
  except
    on EStreamError do Result := False;
  end;
  if not Result then DeleteFile(BackupName(FileName) + '.new');
end;

{ Nil when a program has it }
function TakeLock(const FileName: string): TFileStream;
begin
  try
    if FileExists(FileName) then
      Result := TFileStream.Create(FileName, fmOpenReadWrite or fmShareExclusive)
    else
    begin
      TFileStream.Create(FileName, fmCreate).Free;
      Result := TFileStream.Create(FileName, fmOpenReadWrite or fmShareExclusive);
    end;
  except
    on EStreamError do Result := nil;
  end;
end;

{ Only the files that this unit makes, and then the folder when it is empty }
procedure RemoveCopies(const Folder: string);
var
  Found: TSearchRec;
  Names: TStringList;
  I: Integer;
begin
  Names := TStringList.Create;
  try
    if FindFirst(Folder + '*', faAnyFile and not faDirectory, Found) = 0 then
      try
        repeat
          if (Found.Attr and faDirectory = 0) and ((ExtractFileExt(Found.Name) = '.ask') or
            (ExtractFileExt(Found.Name) = '.new') or (ExtractFileExt(Found.Name) = InfoExt) or
            (Found.Name = LockName)) then Names.Add(Found.Name);
        until FindNext(Found) <> 0;
      finally
        FindClose(Found);
      end;
    for I := 0 to Names.Count - 1 do
      DeleteFile(Folder + Names[I]);
  finally
    Names.Free;
  end;
  RemoveDir(ExcludeTrailingPathDelimiter(Folder));
end;

constructor TSketchAutosave.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMinutes := 5;
  FRevision := -1;
  FKept := TDictionary<Integer, TKept>.Create;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := TickTime;
  FTimer.OnTimer := Tick;
end;

destructor TSketchAutosave.Destroy;
begin
  Finish;
  FKept.Free;
  inherited Destroy;
end;

procedure TSketchAutosave.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FDocuments) then FDocuments := nil;
end;

procedure TSketchAutosave.SetDocuments(Value: TSketchDocuments);
begin
  if Value = FDocuments then Exit;
  if FDocuments <> nil then FDocuments.RemoveFreeNotification(Self);
  FDocuments := Value;
  if FDocuments <> nil then FDocuments.FreeNotification(Self);
end;

procedure TSketchAutosave.SetFolder(const Value: string);
begin
  if Value = FFolder then Exit;
  Finish;
  FFolder := Value;
end;

procedure TSketchAutosave.SetMinutes(Value: Integer);
begin
  FMinutes := EnsureRange(Value, 1, 24 * 60);
  Wait;
end;

procedure TSketchAutosave.SetActive(Value: Boolean);
begin
  if Value = FActive then Exit;
  FActive := Value;
  Wait;
  FTimer.Enabled := FActive and not (csDesigning in ComponentState);
  { Old copies would only be wrong ones later. }
  if not FActive then Finish;
end;

procedure TSketchAutosave.Wait;
begin
  FDue := IncMinute(Now, FMinutes);
end;

procedure TSketchAutosave.Tick(Sender: TObject);
var
  Before: Integer;
begin
  { The clock can be set back. }
  if FDue > IncMinute(Now, FMinutes) then Wait;
  if (FDocuments = nil) or (FDocuments.Modeler = nil) or (Now < FDue) then Exit;
  Before := FRevision;
  FRevision := FDocuments.Modeler.Model.Revision;
  if FDocuments.Modeler.Model.Changing then Exit;
  if (FRevision <> Before) and (SecondsBetween(Now, FDue) < MaxWait) then Exit;
  SaveNow;
  Wait;
end;

function TSketchAutosave.FileOf(Number: Integer): string;
begin
  Result := Format('%s%d.ask', [FOwn, Number]);
end;

procedure TSketchAutosave.Drop(Number: Integer);
begin
  DeleteFile(FileOf(Number));
  DeleteFile(ChangeFileExt(FileOf(Number), InfoExt));
  FKept.Remove(Number);
end;

procedure TSketchAutosave.MakeOwnFolder;
var
  Name: string;
begin
  if FOwn <> '' then Exit;
  Name := Format('%s%s-%d', [IncludeTrailingPathDelimiter(FFolder),
    FormatDateTime('yyyymmdd-hhnnss', Now), GetProcessID]);
  if (FFolder = '') or not ForceDirectories(Name) then
    raise ESketchError.CreateFmt('%s 폴더를 만들 수 없습니다.', [Name]);
  FOwn := IncludeTrailingPathDelimiter(Name);
  FLock := TakeLock(FOwn + LockName);
end;

function TSketchAutosave.SaveNow: Boolean;
var
  I, Number: Integer;
  Item: TSketchDocument;
  Kept: TKept;
  Model: TSketchModel;
  Info: TMemIniFile;
  Name: string;
  Seen: TList<Integer>;
begin
  Result := False;
  if (FDocuments = nil) or (FDocuments.Modeler = nil) or
    FDocuments.Modeler.Model.Changing then Exit;
  Result := True;
  Seen := TList<Integer>.Create;
  try
    for I := 0 to FDocuments.Count - 1 do
    begin
      Item := FDocuments[I];
      if not Item.HasChanges then Continue;
      Seen.Add(Item.Number);
      if FKept.TryGetValue(Item.Number, Kept) and (Kept.Change = Item.Change) and
        (Kept.Original = Item.FileName) and (Kept.Title = Item.Title) then Continue;
      Kept.Change := Item.Change;
      Kept.Original := Item.FileName;
      Kept.Title := Item.Title;
      Model := TSketchModel.Create;
      try
        try
          MakeOwnFolder;
          Item.CopyTo(Model);
          Name := FileOf(Item.Number);
          SaveSketch(Model, Name);
          Info := TMemIniFile.Create(ChangeFileExt(Name, InfoExt));
          try
            Info.WriteString('sketch', 'original', Kept.Original);
            Info.WriteString('sketch', 'title', Kept.Title);
            Info.WriteBool('sketch', 'foreign', Item.IsForeign);
            { Seconds of the world time, so that it can be read with other settings }
            Info.WriteInt64('sketch', 'time', DateTimeToUnix(Now, False));
            Info.UpdateFile;
          finally
            Info.Free;
          end;
          FKept.AddOrSetValue(Item.Number, Kept);
          FLastSaved := Now;
        except
          { The work goes on without a copy. }
          on E: Exception do
          begin
            Result := False;
            FError := E.Message;
          end;
        end;
      finally
        Model.Free;
      end;
    end;
    { Those that are saved or closed }
    for Number in FKept.Keys.ToArray do
      if Seen.IndexOf(Number) < 0 then Drop(Number);
  finally
    Seen.Free;
  end;
  if Result then
    FError := ''
  else if Assigned(FOnError) then
    FOnError(Self);
end;

procedure TSketchAutosave.Finish;
begin
  FreeAndNil(FLock);
  FKept.Clear;
  if FOwn = '' then Exit;
  RemoveCopies(FOwn);
  FOwn := '';
end;

function CompareLeft(const A, B: TLeftSketch): Integer;
begin
  Result := CompareDateTime(B.Time, A.Time);
  if Result = 0 then Result := CompareStr(A.FileName, B.FileName);
end;

function TSketchAutosave.Leftovers: TLeftSketches;
var
  Folders: TStringList;
  Found: TSearchRec;
  Lock: TFileStream;
  I, J: Integer;
  Path: string;
  Left: TLeftSketch;
  Info: TMemIniFile;
  Any: Boolean;
begin
  Result := nil;
  if FFolder = '' then Exit;
  Folders := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(FFolder) + '*', faAnyFile, Found) = 0 then
      try
        repeat
          if (Found.Attr and faDirectory <> 0) and (Found.Name <> '') and
            (Found.Name[1] <> '.') then Folders.Add(Found.Name);
        until FindNext(Found) <> 0;
      finally
        FindClose(Found);
      end;
    for I := 0 to Folders.Count - 1 do
    begin
      Path := IncludeTrailingPathDelimiter(IncludeTrailingPathDelimiter(FFolder) + Folders[I]);
      { Only what this unit has made }
      if (Path = FOwn) or not FileExists(Path + LockName) then Continue;
      Lock := TakeLock(Path + LockName);
      if Lock = nil then Continue;
      Any := False;
      try
        if FindFirst(Path + '*.ask', faAnyFile, Found) = 0 then
          try
            repeat
              Any := True;
              Left := Default(TLeftSketch);
              Left.FileName := Path + Found.Name;
              Left.Time := Found.TimeStamp;
              Info := TMemIniFile.Create(ChangeFileExt(Left.FileName, InfoExt));
              try
                Left.Original := Info.ReadString('sketch', 'original', '');
                Left.Title := Info.ReadString('sketch', 'title', '');
                Left.IsForeign := Info.ReadBool('sketch', 'foreign', False);
                if Info.ValueExists('sketch', 'time') then
                  Left.Time := UnixToDateTime(Info.ReadInt64('sketch', 'time', 0), False);
              finally
                Info.Free;
              end;
              J := Length(Result);
              while (J > 0) and (CompareLeft(Left, Result[J - 1]) < 0) do
                Dec(J);
              Insert(Left, Result, J);
            until FindNext(Found) <> 0;
          finally
            FindClose(Found);
          end;
      finally
        Lock.Free;
      end;
      if not Any then RemoveCopies(Path);
    end;
  finally
    Folders.Free;
  end;
end;

procedure TSketchAutosave.Recover(const Left: TLeftSketch);
var
  Model: TSketchModel;
  Item: TSketchDocument;
begin
  if (FDocuments = nil) or (FDocuments.Modeler = nil) then Exit;
  Model := TSketchModel.Create;
  try
    { When it cannot be read, nothing is open that one has to close. }
    LoadSketch(Model, Left.FileName);
    if not FDocuments.Current.IsBlank then FDocuments.Add;
    FDocuments.Modeler.TakeModel(Model);
  finally
    Model.Free;
  end;
  Item := FDocuments.Current;
  Item.FileName := Left.Original;
  Item.IsForeign := Left.IsForeign;
  Item.MarkChanged;
  FDocuments.Update;
  if SaveNow then Discard(Left);
end;

procedure TSketchAutosave.Discard(const Left: TLeftSketch);
var
  Found: TSearchRec;
  Path: string;
  IsLast: Boolean;
begin
  DeleteFile(Left.FileName);
  DeleteFile(ChangeFileExt(Left.FileName, InfoExt));
  Path := ExtractFilePath(Left.FileName);
  IsLast := FindFirst(Path + '*.ask', faAnyFile, Found) <> 0;
  FindClose(Found);
  if IsLast then RemoveCopies(Path);
end;

end.
