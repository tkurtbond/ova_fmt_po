MODULE OvaText; (* What this program needs of text that Ropes doesn't have *)

(* Every string in this program is a Ropes.Rope, and callers use Ropes
   directly for whatever it provides.  This module adds only what it
   lacks, or names it as the Ada version does, in the forms the Ada
   version's output depends on: decimal integers, its trimming and its
   UTF-8 case mapping (Ropes' own differ: see Trim, FoldCI and ToUpper),
   a growable list of ropes with Join, and a flat copy for the few
   procedures that take an ARRAY OF CHAR.  Most of these are now thin
   wrappers of Ropes' own, which Ropes took over from here and from the
   other programs that use it (Ropes' PLAN.md, Phase E1).  The same
   shape as pobesm2_fmt2's Besm2Text, trimmed to what ova_fmt uses.

   The empty rope is NIL, so "" and "absent" can't be told apart by the
   rope alone: optional fields carry their own has-flags (OvaEntities).
   Lengths are in bytes, as the Ada version's are. *)

IMPORT Ropes, RopesUtf8;

TYPE
  Rope* = Ropes.Rope;

  (* A flat, 0X-terminated copy of a rope: see Chars. *)
  String* = Ropes.Chars;

  Items* = Ropes.Pieces;

  (* A growable list of ropes: items[0 .. n-1], any of which may be NIL
     (the empty rope).  Clear a List before its first use. *)
  List* = RECORD
    items-: Items;
    n-: INTEGER
  END;

VAR
  (* The characters Trim strips. *)
  blanks: Ropes.CharSet;

(* ---- Building ---- *)

(* Appends the text of s, up to its first 0X, to r.  r must have been
   set before (to NIL, for a rope being built up). *)
PROCEDURE Add*(VAR r: Rope; s: ARRAY OF CHAR);
BEGIN r := Ropes.AppendString(r, s)
END Add;

(* i in decimal, with a leading "-" if negative and no blanks: the Ada
   version's Trim (Integer'Image (i), Left). *)
PROCEDURE Int*(i: INTEGER): Rope;
BEGIN RETURN Ropes.FromInt(i)
END Int;

(* Appends i, as Int writes it, to r. *)
PROCEDURE AddInt*(VAR r: Rope; i: INTEGER);
BEGIN r := Ropes.Cat(r, Ropes.FromInt(i))
END AddInt;

(* ---- Trimming ---- *)

(* r without leading and trailing blanks, tabs, line feeds and carriage
   returns: the Ada Trim_Whitespace.  Not just blanks, because a YAML
   literal block scalar ("background: |") ends with a newline.  Not
   Ropes.Trim, which strips form feeds too, but Ropes.TrimSet with
   those four.  r itself if there is nothing to strip. *)
PROCEDURE Trim*(r: Rope): Rope;
BEGIN RETURN Ropes.TrimSet(r, blanks)
END Trim;

(* ---- Case ---- *)

(* The Ada version maps case with Ova_Fmt.Utf8_Case, as UTF-8 (the Ada
   ova_fmt's PLAN.md, §9 item 11): simple mapping, one code point to
   one, from tables generated from the UCD, with invalid UTF-8 passed
   through unchanged.  RopesUtf8 maps the same way, through pounicode's
   tables from the same UCD version, and Ropes' own test-poc checks the
   two agree byte for byte.  Ropes.LowercaseAscii and UppercaseAscii
   map A..Z only. *)

(* r lowered as the Ada version lowers it, Utf8_Case.Lower: the key
   names are sorted by.  Lowered, not folded (RopesUtf8.Fold), since
   the two differ for a few characters, final ς among them. *)
PROCEDURE FoldCI*(r: Rope): Rope;
BEGIN RETURN RopesUtf8.Lower(r)
END FoldCI;

(* r raised as the Ada version raises it, Utf8_Case.Upper: the name in
   the groff-in-reST format's "Attacks & Combat Stats (NAME)"
   caption.  ß stays ß. *)
PROCEDURE ToUpper*(r: Rope): Rope;
BEGIN RETURN RopesUtf8.Upper(r)
END ToUpper;

(* ---- List ---- *)

PROCEDURE Clear*(VAR l: List);
BEGIN l.items := NIL; l.n := 0
END Clear;

PROCEDURE Append*(VAR l: List; r: Rope);
  VAR t: Items; i: INTEGER;
BEGIN
  IF l.items = NIL THEN NEW(l.items, 8); l.n := 0
  ELSIF l.n = LEN(l.items^) THEN
    NEW(t, 2 * l.n);
    FOR i := 0 TO l.n - 1 DO t[i] := l.items[i] END;
    l.items := t
  END;
  l.items[l.n] := r; INC(l.n)
END Append;

(* The items joined with sep between them; NIL (empty) for an empty
   list. *)
PROCEDURE Join*(l: List; sep: ARRAY OF CHAR): Rope;
BEGIN RETURN Ropes.Join(l.items, 0, l.n, sep)
END Join;

(* ---- Flat copies ---- *)

(* The text of r as a 0X-terminated array of exactly Length(r) + 1
   characters, for the procedures that take an ARRAY OF CHAR: Err.String,
   Platform's and polibfyaml's file names.  Never NIL.  Output goes
   through OvaOut.Rope instead, which doesn't copy.  Ropes.ToChars. *)
PROCEDURE Chars*(r: Rope): String;
BEGIN RETURN Ropes.ToChars(r)
END Chars;

BEGIN
  Ropes.MakeCharSet(" ", blanks);
  blanks.has[09H] := TRUE; blanks.has[0AH] := TRUE; blanks.has[0DH] := TRUE
END OvaText.
