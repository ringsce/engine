unit unit_db;
{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, IniFiles,
  sqldb, mysql80conn;        // MySQL 8/9 client; SkipLibraryVersionCheck below accepts both

type
  TAuthResult = (arOk, arInvalidEmail, arWeakPassword, arEmailTaken,
                 arUsernameTaken, arNotFound, arWrongPassword, arDbError);

  TUserInfo = record
    Id:       Integer;
    Email:    string;
    Username: string;
  end;

  TGameDB = class
  private
    FConn:  TMySQL80Connection;
    FTrans: TSQLTransaction;
    function NewQuery: TSQLQuery;
  public
    constructor Create(const IniPath: string);
    destructor  Destroy; override;
    function    IsConnected: Boolean;

    function RegisterUser(const Email, Username, PasswordPlain: string;
                          out User: TUserInfo;
                          out ErrMsg: string): TAuthResult;
    function LoginUser(const Email, PasswordPlain: string;
                       out User: TUserInfo;
                       out ErrMsg: string): TAuthResult;

    { Logs in via a platform identity (Apple Game Center / Google Play
      Games), creating a new account on first sign-in. Needs the
      platform_provider/platform_id columns from projects/schema.sql (its
      CREATE TABLE users already includes them for a fresh install; see
      the migration block at the bottom of that file for an existing
      database). email/password_hash/password_salt are nullable there too,
      for platform-only accounts that never set a password. }
    function LoginOrRegisterByPlatformId(const Provider, PlatformPlayerId,
                       DisplayName: string;
                       out User: TUserInfo;
                       out ErrMsg: string): TAuthResult;
  end;

{ Helpers exported for testing / reuse }
function HashPassword(const Password, SaltHex: string): string;
function RandomSaltHex(NumBytes: Integer = 16): string;
function IsValidEmail(const s: string): Boolean;

implementation

uses
  StrUtils;

const
  MIN_PASSWORD_LEN = 8;

{==================================================================
  Self-contained SHA-256
  ------------------------------------------------------------------
  Standard FIPS 180-4 implementation. Returns lower-case hex.
  Verified against the empty-string and "abc" test vectors:
    SHA256('')    = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934c
                    a495991b7852b855
    SHA256('abc') = ba7816bf8f01cfea414140de5dae2223b00361a396177a9c
                    b410ff61f20015ad
==================================================================}

type
  TSHA256Digest = array[0..31] of Byte;
  TSHA256State  = array[0..7]  of LongWord;
  TSHA256Block  = array[0..63] of Byte;

const
  SHA256_K: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5,
    $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3,
    $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc,
    $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7,
    $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13,
    $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3,
    $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5,
    $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208,
    $90befffa, $a4506ceb, $bef9a3f7, $c67178f2
  );

function RotR32(x: LongWord; n: Byte): LongWord; inline;
begin
  Result := (x shr n) or (x shl (32 - n));
end;

procedure SHA256Compress(var H: TSHA256State; const Block: TSHA256Block);
var
  W: array[0..63] of LongWord;
  a, b, c, d, e, f, g, h_: LongWord;
  s0, s1, ch, maj, t1, t2: LongWord;
  i: Integer;
begin
  for i := 0 to 15 do
    W[i] := (LongWord(Block[i * 4    ]) shl 24) or
            (LongWord(Block[i * 4 + 1]) shl 16) or
            (LongWord(Block[i * 4 + 2]) shl  8) or
             LongWord(Block[i * 4 + 3]);
  for i := 16 to 63 do
  begin
    s0 := RotR32(W[i - 15], 7) xor RotR32(W[i - 15], 18) xor (W[i - 15] shr 3);
    s1 := RotR32(W[i -  2],17) xor RotR32(W[i -  2], 19) xor (W[i -  2] shr 10);
    W[i] := W[i - 16] + s0 + W[i - 7] + s1;
  end;

  a := H[0]; b := H[1]; c := H[2]; d := H[3];
  e := H[4]; f := H[5]; g := H[6]; h_ := H[7];

  for i := 0 to 63 do
  begin
    s1  := RotR32(e, 6) xor RotR32(e, 11) xor RotR32(e, 25);
    ch  := (e and f) xor ((not e) and g);
    t1  := h_ + s1 + ch + SHA256_K[i] + W[i];
    s0  := RotR32(a, 2) xor RotR32(a, 13) xor RotR32(a, 22);
    maj := (a and b) xor (a and c) xor (b and c);
    t2  := s0 + maj;
    h_ := g;  g := f;  f := e;
    e  := d + t1;
    d  := c;  c := b;  b := a;
    a  := t1 + t2;
  end;

  H[0] := H[0] + a;  H[1] := H[1] + b;
  H[2] := H[2] + c;  H[3] := H[3] + d;
  H[4] := H[4] + e;  H[5] := H[5] + f;
  H[6] := H[6] + g;  H[7] := H[7] + h_;
end;

function SHA256OfString(const S: AnsiString): TSHA256Digest;
var
  H: TSHA256State;
  Block: TSHA256Block;
  MsgLen: QWord;
  TotalBits: QWord;
  Idx: PtrUInt;
  BlockPos, i: Integer;
begin
  // Initial hash values
  H[0] := $6a09e667; H[1] := $bb67ae85;
  H[2] := $3c6ef372; H[3] := $a54ff53a;
  H[4] := $510e527f; H[5] := $9b05688c;
  H[6] := $1f83d9ab; H[7] := $5be0cd19;

  FillChar(Block, SizeOf(Block), 0);
  MsgLen    := Length(S);
  TotalBits := MsgLen * 8;

  // Process all full 64-byte blocks
  Idx := 0;
  while Idx + 64 <= MsgLen do
  begin
    Move(S[Idx + 1], Block[0], 64);
    SHA256Compress(H, Block);
    Inc(Idx, 64);
  end;

  // Copy the tail of the message into Block
  BlockPos := 0;
  if Idx < MsgLen then
  begin
    Move(S[Idx + 1], Block[0], MsgLen - Idx);
    BlockPos := MsgLen - Idx;
  end;

  // Append the 0x80 byte
  Block[BlockPos] := $80;
  Inc(BlockPos);

  // If there's no room for the 8-byte length, finish this block and start fresh
  if BlockPos > 56 then
  begin
    while BlockPos < 64 do
    begin
      Block[BlockPos] := 0;
      Inc(BlockPos);
    end;
    SHA256Compress(H, Block);
    BlockPos := 0;
  end;

  // Zero-pad up to byte 56
  while BlockPos < 56 do
  begin
    Block[BlockPos] := 0;
    Inc(BlockPos);
  end;

  // Append the message length in bits as big-endian 64-bit
  Block[56] := Byte(TotalBits shr 56);
  Block[57] := Byte(TotalBits shr 48);
  Block[58] := Byte(TotalBits shr 40);
  Block[59] := Byte(TotalBits shr 32);
  Block[60] := Byte(TotalBits shr 24);
  Block[61] := Byte(TotalBits shr 16);
  Block[62] := Byte(TotalBits shr  8);
  Block[63] := Byte(TotalBits);

  SHA256Compress(H, Block);

  // Output digest, big-endian
  for i := 0 to 7 do
  begin
    Result[i * 4    ] := Byte(H[i] shr 24);
    Result[i * 4 + 1] := Byte(H[i] shr 16);
    Result[i * 4 + 2] := Byte(H[i] shr  8);
    Result[i * 4 + 3] := Byte(H[i]);
  end;
end;

function DigestToHex(const D: TSHA256Digest): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(D) do
    Result := Result + LowerCase(IntToHex(D[i], 2));
end;

{------------------------------------------------------------------}
function RandomSaltHex(NumBytes: Integer): string;
var
  i: Integer;
  b: Byte;
begin
  Result := '';
  for i := 1 to NumBytes do
  begin
    b := Random(256);
    Result := Result + IntToHex(b, 2);
  end;
  Result := LowerCase(Result);
end;

function HashPassword(const Password, SaltHex: string): string;
begin
  // hash = SHA-256( salt || password ) -- hex lower-case
  Result := DigestToHex(SHA256OfString(SaltHex + Password));
end;

function IsValidEmail(const s: string): Boolean;
var
  AtPos, DotPos: Integer;
begin
  AtPos  := Pos('@', s);
  DotPos := RPos('.', s);
  Result := (AtPos > 1) and (DotPos > AtPos + 1) and (DotPos < Length(s));
end;

procedure ClearUser(out User: TUserInfo);
begin
  User.Id       := 0;
  User.Email    := '';
  User.Username := '';
end;

{------------------------------------------------------------------}
constructor TGameDB.Create(const IniPath: string);
var
  Ini: TIniFile;
begin
  inherited Create;
  Randomize;
  Ini := TIniFile.Create(IniPath);
  try
    FConn := TMySQL80Connection.Create(nil);
    FConn.SkipLibraryVersionCheck := True;   // accept MySQL 8.x / 9.x clients too
    FConn.HostName     := Ini.ReadString('database', 'host', 'localhost');
    FConn.DatabaseName := Ini.ReadString('database', 'name', 'ccg_game');
    FConn.UserName     := Ini.ReadString('database', 'user', 'root');
    FConn.Password     := Ini.ReadString('database', 'password', '');
    FConn.Params.Values['Port'] :=
      IntToStr(Ini.ReadInteger('database', 'port', 3306));
    FConn.CharSet := 'utf8mb4';

    FTrans := TSQLTransaction.Create(nil);
    FConn.Transaction := FTrans;
    FTrans.Database   := FConn;

    FConn.Open;     // raise on failure
  finally
    Ini.Free;
  end;
end;

destructor TGameDB.Destroy;
begin
  if Assigned(FTrans) then FTrans.Free;
  if Assigned(FConn)  then FConn.Free;
  inherited;
end;

function TGameDB.IsConnected: Boolean;
begin
  Result := Assigned(FConn) and FConn.Connected;
end;

function TGameDB.NewQuery: TSQLQuery;
begin
  Result := TSQLQuery.Create(nil);
  Result.Database    := FConn;
  Result.Transaction := FTrans;
end;

{------------------------------------------------------------------}
function TGameDB.RegisterUser(const Email, Username, PasswordPlain: string;
                              out User: TUserInfo;
                              out ErrMsg: string): TAuthResult;
var
  Q:   TSQLQuery;
  Salt, Hash: string;
  NewId: Integer;
begin
  ClearUser(User);
  ErrMsg := '';

  if not IsValidEmail(Email) then
  begin
    ErrMsg := 'Please enter a valid email address.';
    Exit(arInvalidEmail);
  end;
  if Length(PasswordPlain) < MIN_PASSWORD_LEN then
  begin
    ErrMsg := Format('Password must be at least %d characters.',
                     [MIN_PASSWORD_LEN]);
    Exit(arWeakPassword);
  end;
  if (Trim(Username) = '') or (Length(Username) < 3) then
  begin
    ErrMsg := 'Username must be at least 3 characters.';
    Exit(arWeakPassword);
  end;

  Q := NewQuery;
  try
    try
      // duplicate checks
      Q.SQL.Text := 'SELECT id FROM users WHERE email = :em';
      Q.ParamByName('em').AsString := Email;
      Q.Open;
      if not Q.EOF then
      begin
        ErrMsg := 'This email is already registered.';
        Q.Close;
        Exit(arEmailTaken);
      end;
      Q.Close;

      Q.SQL.Text := 'SELECT id FROM users WHERE username = :un';
      Q.ParamByName('un').AsString := Username;
      Q.Open;
      if not Q.EOF then
      begin
        ErrMsg := 'This username is already taken.';
        Q.Close;
        Exit(arUsernameTaken);
      end;
      Q.Close;

      // insert user
      Salt := RandomSaltHex(16);
      Hash := HashPassword(PasswordPlain, Salt);

      Q.SQL.Text :=
        'INSERT INTO users (email, username, password_hash, password_salt) ' +
        'VALUES (:em, :un, :hash, :salt)';
      Q.ParamByName('em').AsString   := Email;
      Q.ParamByName('un').AsString   := Username;
      Q.ParamByName('hash').AsString := Hash;
      Q.ParamByName('salt').AsString := Salt;
      Q.ExecSQL;

      // get the inserted id
      Q.SQL.Text := 'SELECT LAST_INSERT_ID() AS id';
      Q.Open;
      NewId := Q.FieldByName('id').AsInteger;
      Q.Close;

      // create profile row
      Q.SQL.Text := 'INSERT INTO player_profiles (user_id) VALUES (:uid)';
      Q.ParamByName('uid').AsInteger := NewId;
      Q.ExecSQL;

      FTrans.Commit;

      User.Id       := NewId;
      User.Email    := Email;
      User.Username := Username;
      Result := arOk;
    except
      on E: Exception do
      begin
        FTrans.Rollback;
        ErrMsg := 'Database error: ' + E.Message;
        Result := arDbError;
      end;
    end;
  finally
    Q.Free;
  end;
end;

{------------------------------------------------------------------}
function TGameDB.LoginUser(const Email, PasswordPlain: string;
                           out User: TUserInfo;
                           out ErrMsg: string): TAuthResult;
var
  Q: TSQLQuery;
  StoredHash, Salt, CalcHash: string;
  Uid: Integer;
begin
  ClearUser(User);
  ErrMsg := '';

  if (Email = '') or (PasswordPlain = '') then
  begin
    ErrMsg := 'Email and password are required.';
    Exit(arNotFound);
  end;

  Q := NewQuery;
  try
    try
      Q.SQL.Text :=
        'SELECT id, username, password_hash, password_salt ' +
        'FROM users WHERE email = :em';
      Q.ParamByName('em').AsString := Email;
      Q.Open;

      if Q.EOF then
      begin
        ErrMsg := 'No account found for that email.';
        Q.Close;
        Exit(arNotFound);
      end;

      Uid           := Q.FieldByName('id').AsInteger;
      User.Username := Q.FieldByName('username').AsString;
      StoredHash    := Q.FieldByName('password_hash').AsString;
      Salt          := Q.FieldByName('password_salt').AsString;
      Q.Close;

      CalcHash := HashPassword(PasswordPlain, Salt);
      if not SameText(CalcHash, StoredHash) then
      begin
        ErrMsg := 'Wrong password.';
        Exit(arWrongPassword);
      end;

      Q.SQL.Text := 'UPDATE users SET last_login = NOW() WHERE id = :uid';
      Q.ParamByName('uid').AsInteger := Uid;
      Q.ExecSQL;
      FTrans.Commit;

      User.Id    := Uid;
      User.Email := Email;
      Result := arOk;
    except
      on E: Exception do
      begin
        FTrans.Rollback;
        ErrMsg := 'Database error: ' + E.Message;
        Result := arDbError;
      end;
    end;
  finally
    Q.Free;
  end;
end;

{------------------------------------------------------------------}
function TGameDB.LoginOrRegisterByPlatformId(const Provider, PlatformPlayerId,
  DisplayName: string; out User: TUserInfo; out ErrMsg: string): TAuthResult;
var
  Q: TSQLQuery;
  Uid, Attempt: Integer;
  BaseUsername, CandidateUsername: string;
begin
  ClearUser(User);
  ErrMsg := '';

  if (Provider = '') or (PlatformPlayerId = '') then
  begin
    ErrMsg := 'Missing platform identity.';
    Exit(arNotFound);
  end;

  Q := NewQuery;
  try
    try
      // Existing account already linked to this platform identity?
      Q.SQL.Text :=
        'SELECT id, email, username FROM users ' +
        'WHERE platform_provider = :pv AND platform_id = :pid';
      Q.ParamByName('pv').AsString  := Provider;
      Q.ParamByName('pid').AsString := PlatformPlayerId;
      Q.Open;

      if not Q.EOF then
      begin
        Uid           := Q.FieldByName('id').AsInteger;
        User.Email    := Q.FieldByName('email').AsString;
        User.Username := Q.FieldByName('username').AsString;
        Q.Close;

        Q.SQL.Text := 'UPDATE users SET last_login = NOW() WHERE id = :uid';
        Q.ParamByName('uid').AsInteger := Uid;
        Q.ExecSQL;
        FTrans.Commit;

        User.Id := Uid;
        Result := arOk;
        Exit;
      end;
      Q.Close;

      // First sign-in via this platform identity: create a new account.
      // Usernames are unique in this schema, so pick one from DisplayName
      // and disambiguate with a numeric suffix on collision.
      BaseUsername := Trim(DisplayName);
      if BaseUsername = '' then
        BaseUsername := Provider + '_player';

      CandidateUsername := BaseUsername;
      Attempt := 0;
      repeat
        Q.SQL.Text := 'SELECT id FROM users WHERE username = :un';
        Q.ParamByName('un').AsString := CandidateUsername;
        Q.Open;
        if Q.EOF then
        begin
          Q.Close;
          Break;
        end;
        Q.Close;
        Inc(Attempt);
        CandidateUsername := BaseUsername + IntToStr(Attempt);
      until Attempt > 1000;

      Q.SQL.Text :=
        'INSERT INTO users (platform_provider, platform_id, username) ' +
        'VALUES (:pv, :pid, :un)';
      Q.ParamByName('pv').AsString  := Provider;
      Q.ParamByName('pid').AsString := PlatformPlayerId;
      Q.ParamByName('un').AsString  := CandidateUsername;
      Q.ExecSQL;

      Q.SQL.Text := 'SELECT LAST_INSERT_ID() AS id';
      Q.Open;
      Uid := Q.FieldByName('id').AsInteger;
      Q.Close;

      Q.SQL.Text := 'INSERT INTO player_profiles (user_id) VALUES (:uid)';
      Q.ParamByName('uid').AsInteger := Uid;
      Q.ExecSQL;

      FTrans.Commit;

      User.Id       := Uid;
      User.Email    := '';
      User.Username := CandidateUsername;
      Result := arOk;
    except
      on E: Exception do
      begin
        FTrans.Rollback;
        ErrMsg := 'Database error: ' + E.Message;
        Result := arDbError;
      end;
    end;
  finally
    Q.Free;
  end;
end;

end.
