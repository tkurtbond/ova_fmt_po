MODULE OvaMarkup; (* The emphasis in the YAML's prose, for -S and -X *)

(* The Ada Ova_Fmt.Markup: the emphasis of the YAML's prose, which -S
   typesets in troff's faces and -X, whose form fields can't show it,
   drops the markers of.  The other formats pass the prose through.

   The prose is reST or Markdown; only emphasis is read, as Markdown
   writes it: *italic*, **bold**, ***bold italic***.  An opening run of
   one to three asterisks comes at the start, or after a blank, ASCII
   punctuation or U+2000 .. U+206F (dashes, quotes), and is followed by
   a non-blank; it is closed by the next run of as many asterisks that
   follows a non-blank and is followed by the end, a blank, ASCII
   punctuation or U+2000 .. U+206F, before the end of the paragraph (an
   LF, which OvaCommon.Reflow puts between paragraphs).  Emphasis
   doesn't nest.  A run with no closer, or of four or more, is text.
   A backslash before an asterisk or a backslash makes it literal; any
   other backslash is itself.  Decided by the user, 2026-12-13 (the Ada
   repo's PLAN.md, section 9, item 12).

   Indexes are from 0; t[0 .. n-1] is the text. *)

IMPORT OvaText, Ropes;

CONST
  (* A byte's mark. *)
  Hidden* = 0;       (* a marker, or the backslash of an escape *)
  Plain* = 1;
  Italic* = 2;
  Bold* = 3;
  BoldItalic* = 4;   (* Italic .. BoldItalic: the Ada Emphasis *)

  LF = 0AX;

  (* A word's face inside InItalic's italic wrapper. *)
  Roman = 0; Ital = 1; Bld = 2; BldIta = 3;

TYPE
  Rope = Ropes.Rope;
  MarkArray* = POINTER TO ARRAY OF INTEGER;

PROCEDURE IsBlank(c: CHAR): BOOLEAN;
BEGIN RETURN (c = " ") OR (c = 09X) OR (c = LF) OR (c = 0DX)
END IsBlank;

PROCEDURE IsPunctuation(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c >= "!") & (c <= "/") OR (c >= ":") & (c <= "@")
    OR (c >= "[") & (c <= "`") OR (c >= "{") & (c <= "~")
END IsPunctuation;

(* Whether U+2000 .. U+206F, General Punctuation, starts at t[i]: E2 80
   or E2 81, then a continuation byte. *)
PROCEDURE GeneralPunctuationAt(VAR t: ARRAY OF CHAR; n, i: INTEGER): BOOLEAN;
BEGIN
  RETURN (i + 2 <= n - 1) & (t[i] = 0E2X) & (t[i + 1] >= 80X) & (t[i + 1] <= 81X)
    & (t[i + 2] >= 80X) & (t[i + 2] <= 0BFX)
END GeneralPunctuationAt;

(* What may come before an opener: the start, a blank, punctuation. *)
PROCEDURE OpensAfter(VAR t: ARRAY OF CHAR; n, i: INTEGER): BOOLEAN;
BEGIN
  RETURN (i = 0) OR IsBlank(t[i - 1]) OR IsPunctuation(t[i - 1])
    OR (i - 3 >= 0) & GeneralPunctuationAt(t, n, i - 3)
END OpensAfter;

(* What may come after a closer: the end, a blank, punctuation. *)
PROCEDURE ClosesBefore(VAR t: ARRAY OF CHAR; n, i: INTEGER): BOOLEAN;
BEGIN
  RETURN (i >= n) OR IsBlank(t[i]) OR IsPunctuation(t[i]) OR GeneralPunctuationAt(t, n, i)
END ClosesBefore;

PROCEDURE IsEscape(VAR t: ARRAY OF CHAR; n, i: INTEGER): BOOLEAN;
BEGIN RETURN (t[i] = "\") & (i < n - 1) & ((t[i + 1] = "*") OR (t[i + 1] = "\"))
END IsEscape;

(* The last index of the run of asterisks starting at t[i]. *)
PROCEDURE RunEnd(VAR t: ARRAY OF CHAR; n, i: INTEGER): INTEGER;
BEGIN
  WHILE (i < n - 1) & (t[i + 1] = "*") DO INC(i) END;
  RETURN i
END RunEnd;

(* The start of the closer of a run of k asterisks, searched for from
   from; -1 if there is none before the paragraph ends. *)
PROCEDURE Closer(VAR t: ARRAY OF CHAR; n, from, k: INTEGER): INTEGER;
  VAR i, j: INTEGER;
BEGIN
  i := from;
  WHILE i < n DO
    IF t[i] = LF THEN RETURN -1
    ELSIF IsEscape(t, n, i) THEN INC(i, 2)
    ELSIF t[i] = "*" THEN
      j := RunEnd(t, n, i);
      IF (j - i + 1 = k) & ~IsBlank(t[i - 1]) & ClosesBefore(t, n, j + 1) THEN RETURN i END;
      i := j + 1
    ELSE INC(i)
    END
  END;
  RETURN -1
END Closer;

(* Each byte of t[0 .. n-1]'s mark.  The bytes inside a span, blanks
   included, have its emphasis. *)
PROCEDURE Marks*(VAR t: ARRAY OF CHAR; n: INTEGER): MarkArray;
  VAR m: MarkArray; cur, close, k, i, j, x: INTEGER;
BEGIN
  NEW(m, n + 1);
  cur := Plain; close := -1; k := 0; i := 0;
  WHILE i < n DO
    IF (cur # Plain) & (i = close) THEN
      FOR x := i TO i + k - 1 DO m[x] := Hidden END;
      INC(i, k); cur := Plain
    ELSIF IsEscape(t, n, i) THEN
      m[i] := Hidden; m[i + 1] := cur; INC(i, 2)
    ELSIF (t[i] = "*") & (cur = Plain) THEN
      j := RunEnd(t, n, i); k := j - i + 1; close := -1;
      IF (k <= 3) & OpensAfter(t, n, i) & (j < n - 1) & ~IsBlank(t[j + 1]) THEN
        close := Closer(t, n, j + 1, k)
      END;
      IF close >= 0 THEN
        FOR x := i TO j DO m[x] := Hidden END;
        cur := Italic + k - 1
      ELSE
        FOR x := i TO j DO m[x] := Plain END
      END;
      i := j + 1
    ELSE
      m[i] := cur; INC(i)
    END
  END;
  RETURN m
END Marks;

(* r without its Hidden bytes: what a reader sees, without the
   emphasis. *)
PROCEDURE Strip*(r: Rope): Rope;
  VAR t, u: OvaText.String; m: MarkArray; n, i, k: INTEGER;
BEGIN
  t := OvaText.Chars(r); n := SHORT(LEN(t^)) - 1;
  m := Marks(t^, n);
  NEW(u, n + 1); k := 0;
  FOR i := 0 TO n - 1 DO
    IF m[i] # Hidden THEN u[k] := t[i]; INC(k) END
  END;
  RETURN Ropes.FromSubchars(u^, 0, k)
END Strip;

(* r with each "\" and "*" escaped, so that Marks finds none of it
   Hidden and all of it Plain: for text that isn't markup (a name, an
   NPC type) joined to text that is. *)
PROCEDURE Literal*(r: Rope): Rope;
  VAR t, u: OvaText.String; n, i, k: INTEGER;
BEGIN
  t := OvaText.Chars(r); n := SHORT(LEN(t^)) - 1;
  NEW(u, 2 * n + 1); k := 0;
  FOR i := 0 TO n - 1 DO
    IF (t[i] = "\") OR (t[i] = "*") THEN u[k] := "\"; INC(k) END;
    u[k] := t[i]; INC(k)
  END;
  RETURN Ropes.FromSubchars(u^, 0, k)
END Literal;

(* "*", "**" or "***", for emphasis e. *)
PROCEDURE Marker*(e: INTEGER): Rope;
BEGIN
  ASSERT((e >= Italic) & (e <= BoldItalic));
  IF e = Italic THEN RETURN Ropes.FromString("*")
  ELSIF e = Bold THEN RETURN Ropes.FromString("**")
  ELSE RETURN Ropes.FromString("***")
  END
END Marker;

(* Whether t[k] is an emphasis's marker. *)
PROCEDURE IsMarker(VAR t: ARRAY OF CHAR; m: MarkArray; k: INTEGER): BOOLEAN;
BEGIN RETURN (m[k] = Hidden) & (t[k] = "*")
END IsMarker;

(* Whether t[k] is an asterisk that is text, not already escaped. *)
PROCEDURE IsBare(VAR t: ARRAY OF CHAR; m: MarkArray; k: INTEGER): BOOLEAN;
BEGIN RETURN (m[k] # Hidden) & (t[k] = "*") & ~((k > 0) & (m[k - 1] = Hidden))
END IsBare;

(* t[a .. b] put at u[k], without its markers and with its bare
   asterisks escaped. *)
PROCEDURE PutBody(VAR t: ARRAY OF CHAR; m: MarkArray; a, b: INTEGER; VAR u: ARRAY OF CHAR; VAR k: INTEGER);
  VAR x: INTEGER;
BEGIN
  FOR x := a TO b DO
    IF IsBare(t, m, x) THEN u[k] := "\"; INC(k) END;
    IF ~IsMarker(t, m, x) THEN u[k] := t[x]; INC(k) END
  END
END PutBody;

(* The marker of face f put at u[k]: none for roman, and "**" for bold
   italic without hasBoldItalic. *)
PROCEDURE PutOpener(f: INTEGER; hasBoldItalic: BOOLEAN; VAR u: ARRAY OF CHAR; VAR k: INTEGER);
  VAR c: INTEGER;
BEGIN
  IF f = Roman THEN c := 0 ELSIF f = Ital THEN c := 1
  ELSIF (f = BldIta) & hasBoldItalic THEN c := 3 ELSE c := 2
  END;
  WHILE c > 0 DO u[k] := "*"; INC(k); DEC(c) END
END PutOpener;

(* The face of the word t[a .. b]: its first emphasis's, reversed, or
   italic. *)
PROCEDURE WordFace(m: MarkArray; a, b: INTEGER): INTEGER;
  VAR x: INTEGER;
BEGIN
  FOR x := a TO b DO
    IF m[x] = Italic THEN RETURN Roman
    ELSIF m[x] = Bold THEN RETURN BldIta
    ELSIF m[x] = BoldItalic THEN RETURN Bld
    END
  END;
  RETURN Ital
END WordFace;

(* The Ada In_Italic: r wrapped in *italic*, for OvaCommon.Italic, with
   r's own emphasis reversed, as type sets emphasis inside italic: *x*
   roman, **x** bold italic ("**", bold, without hasBoldItalic, for
   reST, which has none), ***x*** bold.  Neither markup nests, so the
   wrapper is closed before each span and opened again after it, and
   only between words, since a marker needs a blank or the end on its
   outer side: a word with any emphasis is set wholly in its reversed
   face.  Escapes are kept, and an asterisk that is text is escaped,
   since pandoc's own Markdown closes an italic at the "* " of "5 * 3".
   Text with no emphasis and no asterisk is wrapped as it always was.
   Decided by the user (2026-12-13). *)
PROCEDURE InItalic*(r: Rope; hasBoldItalic: BOOLEAN): Rope;
  VAR t, u, blanks: OvaText.String; m: MarkArray;
    n, i, j, k, x, nb, f, cur: INTEGER; open, marked: BOOLEAN;
BEGIN
  t := OvaText.Chars(r); n := SHORT(LEN(t^)) - 1;
  m := Marks(t^, n);
  (* Each byte escaped, and each word's two runs of markers. *)
  NEW(u, 8 * n + 8); NEW(blanks, n + 1); k := 0;
  marked := FALSE;
  FOR i := 0 TO n - 1 DO IF IsMarker(t^, m, i) THEN marked := TRUE END END;
  IF ~marked THEN
    u[0] := "*"; k := 1; PutBody(t^, m, 0, n - 1, u^, k); u[k] := "*"; INC(k)
  ELSE
    open := FALSE; cur := Ital; nb := 0; i := 0;
    WHILE i < n DO
      IF IsBlank(t[i]) THEN blanks[nb] := t[i]; INC(nb); INC(i)
      ELSE
        j := i;
        WHILE (j < n - 1) & ~IsBlank(t[j + 1]) DO INC(j) END;
        f := WordFace(m, i, j);
        IF open & (f # cur) THEN PutOpener(cur, hasBoldItalic, u^, k); open := FALSE END;
        FOR x := 0 TO nb - 1 DO u[k] := blanks[x]; INC(k) END;
        nb := 0;
        IF ~open THEN PutOpener(f, hasBoldItalic, u^, k); open := TRUE; cur := f END;
        PutBody(t^, m, i, j, u^, k);
        i := j + 1
      END
    END;
    IF open THEN PutOpener(cur, hasBoldItalic, u^, k) END;
    FOR i := 0 TO nb - 1 DO u[k] := blanks[i]; INC(k) END
  END;
  RETURN Ropes.FromSubchars(u^, 0, k)
END InItalic;

END OvaMarkup.
