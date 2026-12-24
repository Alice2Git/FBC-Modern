'' Lambda expressions -- non-capturing
''
'' Sketch S.3.  'function( byval x as long ) as long ... end function' in
'' EXPRESSION position, producing an ordinary procedure pointer:
''
''     dim double_ as function( byval x as long ) as long = _
''         function( byval x as long ) as long : return x * 2 : end function
''
'' No compatibility risk: 'function' and 'sub' in expression position are a
'' syntax error today -- verified against this compiler, not assumed:
''
''     error 9: Expected expression, found 'function'
''
'' A non-capturing lambda lowers to a plain module-level procedure plus its
'' address, so the result is type-identical to '@myproc' and passes to any
'' matching procptr parameter -- every Win32-style callback keeps working.
''
'' THE SHAPE OF THE PROBLEM.  A procedure body cannot be parsed where the
'' expression sits: astProcBegin/astProcEnd are not a stack, so a body cannot be
'' opened while another is open.  The generics work already solved this for
'' member bodies, and this file reuses that solution wholesale -- capture the
'' tokens, replay the HEADER immediately at module level so the call site has a
'' real symbol to point at, and queue the BODY until the parser next reaches a
'' module-level statement boundary.

#include once "fb.bi"
#include once "fbint.bi"
#include once "parser.bi"
#include once "ast.bi"

const LAMBDA_MAXCAPTURES = 32

'' One entry of a capture list.
type FB_LAMBDACAP
	id              as zstring * FB_MAXNAMELEN+1   '' the name as written
	sym             as FBSYMBOL ptr                '' the captured local
	isref           as integer                     '' BYREF, rather than BYVAL
	fld             as zstring * FB_MAXNAMELEN+1   '' the closure field's name
end type

'' One lambda owing a body replay.
type FB_LAMBDA
	sym             as FBSYMBOL ptr             '' the synthesised procedure
	kindtk          as integer                  '' FB_TK_SUB or FB_TK_FUNCTION
	hdrhead         as FB_GENTOK ptr            '' '( params )' + optional 'as <type>'
	hdrtail         as FB_GENTOK ptr
	tokhead         as FB_GENTOK ptr            '' the body, terminator NOT included
	toktail         as FB_GENTOK ptr
	srcline         as integer
	srcfile         as zstring ptr
	done            as integer

	'' The generic instantiation this lambda was WRITTEN inside -- the namespace
	'' holding its type parameters -- or NULL when written outside every
	'' generic. The body is parsed in that context and no other; see
	'' lambdaDrainBodies( ).
	instns          as FBSYMBOL ptr

	'' The namespace the lambda is WRITTEN in.  Every replay of it is parsed at
	'' module level in the global namespace, so this is pushed onto the search
	'' chain for the replay, as a generic's declaring namespace is; without it
	'' a lambda body inside 'namespace NS' could not see NS's CONSTs and ENUMs.
	declns          as FBSYMBOL ptr

	'' Tipurile locale vizibile unde e scris lambda-ul, sau NULL.  Procedura lor
	'' s-a terminat când se compilează corpul.
	sitetypes       as FB_SITETYPES ptr

	'' capturing lambdas only
	clo             as FBSYMBOL ptr             '' the synthesised closure struct
	capcount        as integer
	caps( 0 to LAMBDA_MAXCAPTURES-1 ) as FB_LAMBDACAP
end type

type FB_LAMBDACTX
	inited          as integer
	list            as TLIST
	pending         as integer
	draining        as integer

	'' Non-zero while a lambda replay is running.
	''
	'' cProgram( ) calls lambdaDrainBodies( ) at its own statement boundaries,
	'' and a HEADER replay runs cProgram( ) -- so a second lambda's header
	'' replay would drain the FIRST lambda's body from inside it, opening a
	'' procedure body while one was already open. That is exactly the
	'' astProcBegin/astProcEnd-is-not-a-stack limit this whole design exists to
	'' avoid, reached through a back door. Symptom: any two lambdas in one
	'' procedure, and the enclosing 'end sub' was reported as
	'' 'error 126: Expected END FUNCTION'.
	inreplay        as integer

	'' Non-zero while a lambda HEADER (or closure declaration) is replayed.
	''
	'' That replay runs in the middle of the expression the lambda is written
	'' in, and its cProgram( ) reaches statement boundaries of its own, where
	'' generic member bodies used to be drained -- with the parser still in
	'' that expression's state.  FB_PARSEROPT_ISEXPR was still set, so every
	'' SUB call in statement position inside those bodies was refused as
	'' 'error 17: Syntax error'.  It needed two lambdas in one statement:
	'' the second one's header replay drained the bodies of an instantiation
	'' the first one had caused, as in
	''     xWhereOn( xWhere( l, lambda1 ), lambda2 )
	'' See lambdaInHeaderReplay( ).
	inheader        as integer
end type

dim shared as FB_LAMBDACTX lambdactx

'' The same flags the generic capture uses, and for the same reason: the body is
'' re-parsed as source, not expanded as a macro.
#define LAMTOK_FLAGS (LEXCHECK_NOSUFFIX or LEXCHECK_NOQUOTES)

'' A local copy of the generic capture's token appender: that one is private to
'' parser-generic-capture.bas, and widening its visibility for fifteen lines
'' would couple two features that only happen to share a data structure.
private function hAddTok _
	( _
		byref head as FB_GENTOK ptr, _
		byref tail as FB_GENTOK ptr, _
		byval text as const zstring ptr, _
		byval linenum as integer _
	) as FB_GENTOK ptr

	dim as FB_GENTOK ptr n = callocate( len( FB_GENTOK ) )

	n->type = FB_DEFTOK_TYPE_TEX
	n->text = ZstrAllocate( len( *text ) )
	*n->text = *text
	n->linenum = linenum
	n->glued = (lexGetAfterSpace( ) = FALSE)
	n->prev = tail
	n->next = NULL

	if( tail ) then
		tail->next = n
	else
		head = n
	end if
	tail = n

	function = n
end function

'' Capture '( params )' and then the optional result type.
''
'' hCaptureProcHeader( ) next door is LINE-terminated, which is right for a
'' generic procedure -- its header is the whole line -- and wrong here: a lambda
'' sits mid-expression and its body can begin on the same line.
''
'' So the parameter list is taken by PAREN BALANCE, and whatever follows it is
'' taken up to the first ':' or end of line at paren depth zero. Depth zero is
'' what makes a procptr result type work, since that type has parentheses of its
'' own:
''
''     function( ) as function( byval x as long ) as long : ... : end function
''             ^^^ params      ^^^^^^^^^^^^^^^^^^^^^^^^^^ result type
private function hCaptureLambdaHeader( byval lam as FB_LAMBDA ptr ) as integer
	dim as integer depth = any

	'' An optional calling convention comes between the keyword and the '('.
	'' Not optional in practice: qsort's comparator is CDECL and most Win32
	'' callbacks are STDCALL, so without this the lambda cannot be used for the
	'' very APIs that motivate the feature.
	select case lexGetToken( LAMTOK_FLAGS )
	case FB_TK_CDECL, FB_TK_STDCALL, FB_TK_PASCAL, FB_TK_THISCALL
		hAddTok( lam->hdrhead, lam->hdrtail, lexGetText( ), lexLineNum( ) )
		lexSkipToken( LAMTOK_FLAGS )
	end select

	if( lexGetToken( LAMTOK_FLAGS ) <> CHAR_LPRNT ) then
		errReport( FB_ERRMSG_EXPECTEDLPRNT )
		return FALSE
	end if

	depth = 0
	do
		select case lexGetToken( LAMTOK_FLAGS )
		case FB_TK_EOF, FB_TK_EOL
			errReport( FB_ERRMSG_UNBALANCEDLAMBDAHEADER )
			return FALSE

		case CHAR_LPRNT
			depth += 1

		case CHAR_RPRNT
			depth -= 1
		end select

		hAddTok( lam->hdrhead, lam->hdrtail, lexGetText( ), lexLineNum( ) )
		lexSkipToken( LAMTOK_FLAGS )
	loop while( depth > 0 )

	'' the result type, if any -- to ':' or end of line, at depth zero
	depth = 0
	do
		select case lexGetToken( LAMTOK_FLAGS )
		case FB_TK_EOF
			errReport( FB_ERRMSG_UNBALANCEDLAMBDAHEADER )
			return FALSE

		case FB_TK_EOL, FB_TK_COMMENT, FB_TK_REM
			exit do

		case FB_TK_STMTSEP
			if( depth = 0 ) then
				exit do
			end if

		case CHAR_LPRNT
			depth += 1

		case CHAR_RPRNT
			depth -= 1
		end select

		hAddTok( lam->hdrhead, lam->hdrtail, lexGetText( ), lexLineNum( ) )
		lexSkipToken( LAMTOK_FLAGS )
	loop

	'' drop the ':' or EOL that ended the header
	select case lexGetToken( LAMTOK_FLAGS )
	case FB_TK_EOL, FB_TK_STMTSEP
		lexSkipToken( LAMTOK_FLAGS )
	end select

	function = TRUE
end function

'' Does the SUB|FUNCTION at the current token OPEN a lambda?
''
'' The parser proper needs no such test: cLambdaExpr( ) is reached from
'' cAtom( ) only, so there a SUB|FUNCTION is a lambda by position. The two
'' token-level captures that run BEFORE any parse -- a lambda's own body
'' (hCaptureLambdaBody below) and a generic procedure's body
'' (hCaptureProcBody in parser-generic-capture.bas) -- have no position to go
'' by, and need to know where nested lambdas begin so that a nested
'' 'END SUB|FUNCTION' is not taken as their own terminator.
''
'' Both got it wrong, in opposite directions:
''   - the generic capture ignored lambdas and stopped at the FIRST
''     'end <kind>', so a 'function' lambda inside a generic function cut the
''     generic's body short, and everything after it was parsed at module level;
''   - the lambda capture counted EVERY SUB|FUNCTION as an opening, so
''     'function = x' or 'dim cb as sub( )' inside a lambda left it unterminated.
''
'' The keywords appear in a procedure body in exactly these other roles, none of
'' which is followed by what a lambda's header must start with:
''     function = x              result assignment    -- next is '='
''     exit sub / end function   block keywords       -- END/EXIT handled by
''                                                       the callers, next is EOL
'' and as a procedure TYPE, which IS followed by '(' but only ever in type
'' position:
''     dim cb as sub( ... )              after AS
''     cast( function( ... ) as T, p )   first argument of a type-taking
''     cptr( ... ) / sizeof( ... ) / typeof( ... )      intrinsic
''
'' prevtk / prevprevtk are the two tokens before this one, or INVALID.
function lambdaOpensHere _
	( _
		byval prevtk as integer, _
		byval prevprevtk as integer, _
		byval flags as integer _
	) as integer

	select case lexGetToken( flags )
	case FB_TK_SUB, FB_TK_FUNCTION
	case else
		return FALSE
	end select

	'' what a lambda header starts with: '(' params, '[' captures, or a
	'' calling convention -- see hCaptureList( ) and hCaptureLambdaHeader( )
	select case lexGetLookAhead( 1, flags )
	case CHAR_LPRNT, CHAR_LBRACKET, _
	     FB_TK_CDECL, FB_TK_STDCALL, FB_TK_PASCAL, FB_TK_THISCALL
	case else
		return FALSE
	end select

	'' a procedure type
	if( prevtk = FB_TK_AS ) then
		return FALSE
	end if

	if( prevtk = CHAR_LPRNT ) then
		select case prevprevtk
		case FB_TK_CAST, FB_TK_CPTR, FB_TK_SIZEOF, FB_TK_TYPEOF
			return FALSE
		end select
	end if

	function = TRUE
end function

'' Capture the body up to its matching END SUB|FUNCTION, which is consumed but
'' not recorded.
''
'' DEPTH-COUNTED: a lambda inside a lambda would otherwise truncate the outer
'' capture at the inner one's terminator. Only a SUB|FUNCTION that really opens
'' a lambda counts -- see lambdaOpensHere( ).
private sub hRecordLamTok _
	( _
		byval lam as FB_LAMBDA ptr, _
		byref prevtk as integer, _
		byref prevprevtk as integer _
	)

	hAddTok( lam->tokhead, lam->toktail, lexGetText( ), lexLineNum( ) )
	prevprevtk = prevtk
	prevtk = lexGetToken( LAMTOK_FLAGS )
	lexSkipToken( LAMTOK_FLAGS )
end sub

private function hCaptureLambdaBody( byval lam as FB_LAMBDA ptr ) as integer
	dim as integer depth = 1, tk = any

	'' the two tokens before the current one, for lambdaOpensHere( ); the body
	'' starts after the ':' or EOL that ended the header
	dim as integer prevtk = FB_TK_STMTSEP, prevprevtk = INVALID

	do
		tk = lexGetToken( LAMTOK_FLAGS )

		select case as const tk
		case FB_TK_EOF
			errReport( FB_ERRMSG_UNBALANCEDLAMBDABODY )
			return FALSE

		'' comments are not part of the body, as in the generic capture: an
		'' 'end sub' inside one must not end it, and the replay text puts the
		'' body's first line after a ':' when it starts on the header's line,
		'' where a comment would swallow the rest
		case FB_TK_COMMENT, FB_TK_REM
			do
				lexSkipToken( LAMTOK_FLAGS )
				select case lexGetToken( LAMTOK_FLAGS )
				case FB_TK_EOL, FB_TK_EOF
					exit do
				end select
			loop
			continue do

		'' 'exit sub' / 'exit function' name the kind without opening one, so
		'' both tokens are recorded together and the second is never examined
		case FB_TK_EXIT
			hRecordLamTok( lam, prevtk, prevprevtk )
			hRecordLamTok( lam, prevtk, prevprevtk )
			continue do

		case FB_TK_END
			select case lexGetLookAhead( 1, LAMTOK_FLAGS )
			case FB_TK_SUB, FB_TK_FUNCTION
				depth -= 1
				if( depth = 0 ) then
					'' our own terminator: consume both without recording
					lexSkipToken( LAMTOK_FLAGS )
					lexSkipToken( LAMTOK_FLAGS )
					exit do
				end if

				'' a nested lambda closing -- record both together, or the
				'' SUB|FUNCTION would be re-examined as a possible opening
				hRecordLamTok( lam, prevtk, prevprevtk )
				hRecordLamTok( lam, prevtk, prevprevtk )
				continue do
			end select

		case FB_TK_SUB, FB_TK_FUNCTION
			'' a nested lambda opening -- NOT 'function = x', not a procedure
			'' type such as 'dim cb as sub( )'
			if( lambdaOpensHere( prevtk, prevprevtk, LAMTOK_FLAGS ) ) then
				depth += 1
			end if
		end select

		hRecordLamTok( lam, prevtk, prevprevtk )
	loop


	function = TRUE
end function

'' A per-MODULE component for synthesised names.
''
'' symbUniqueId( ) is unique within one module only, so two modules that each
'' contain a lambda both produced 'LT_0003' and the link failed:
''
''     multiple definition of `LT_0003'
''     multiple definition of `LT_0004::__FBINVOKE(int)'
''
'' 'private' would fix the plain procedure but not the closure, whose
'' __FBINVOKE is a member of a module-level struct and cannot be given internal
'' linkage. So the NAME carries the module instead, and both kinds are fixed by
'' the same rule.
''
'' Derived from the source file name, which is stable for a given file and
'' therefore keeps the name deterministic -- separate compilation requires that
'' the same source produce the same symbol every time.
private function hModuleTag( ) as string
	'' Recomputed per call, NOT cached in a static: fbc compiles every module
	'' of a multi-module build in ONE process, so a process-lifetime cache
	'' handed the second module the first module's tag and the link failed
	'' exactly as before.
	dim as ulongint h = 1469598103934665603ull      '' FNV-1a
	dim as string nm = env.inf.name

	for i as integer = 0 to len( nm )-1
		h xor= nm[i]
		h *= 1099511628211ull
	next

	function = hex( culngint( h ) )
end function

private function hKeyword( byval kindtk as integer ) as string
	if( kindtk = FB_TK_SUB ) then
		return "sub"
	end if
	function = "function"
end function

'' Source lines in the replay texts below.
''
'' A replay counts lines from the LFs in its text (see lexLineNum), and the text
'' around a lambda's tokens is the compiler's own: the procedure's name, the
'' closure struct, the capture aliases.  Every LF of that used to push the body
'' down -- with one capture, an error on the lambda's second line was reported
'' five lines further on.  So the header line starts with a line mark of the
'' header's first line, the capture aliases share the header's last line, and
'' the body starts from a line mark of its own first line.

'' The header's line mark, at the start of the line the header is pasted into.
private function hHeaderLineMark( byval lam as FB_LAMBDA ptr ) as string
	function = genLineMark( lam->hdrhead->linenum )
end function

'' One BYREF alias per capture, appended to the header line with ':' -- they
'' have no source line of their own, and an error in one is the capture's,
'' which the header line shows.
private function hCaptureAliases( byval lam as FB_LAMBDA ptr ) as string
	dim as string res

	for i as integer = 0 to lam->capcount-1
		with lam->caps( i )
			if( .isref ) then
				res += " : dim byref as typeof( *this." + .fld + " ) " + _
				       .id + " = *this." + .fld
			else
				res += " : dim byref as typeof( this." + .fld + " ) " + _
				       .id + " = this." + .fld
			end if
		end with
	next

	function = res
end function

'' The body and the terminator, to follow the header line.  A body that starts
'' on the header's own line ('sub( ) : n += 1 : end sub') stays on it.
private function hBodyText( byval lam as FB_LAMBDA ptr ) as string
	dim as string kw = hKeyword( lam->kindtk )
	dim as integer firstline = any
	dim as string body = genFlattenTokens( lam->tokhead, firstline )
	dim as string res

	if( lam->tokhead = NULL ) then
		return LFCHAR + "end " + kw
	end if

	if( firstline <= lam->hdrtail->linenum ) then
		'' the header line's own EOL (after a comment) needs no ':'
		if( *lam->tokhead->text = LFCHAR ) then
			res = " " + body
		else
			res = " : " + body
		end if
	else
		res = LFCHAR + genLineMark( firstline ) + body
	end if

	'' the terminator on a line of its own, even after a one-line body: an error
	'' skips the rest of its line, and must not skip the terminator with it
	if( *lam->toktail->text = LFCHAR ) then
		res += "end " + kw
	else
		res += LFCHAR + "end " + kw
	end if

	function = res
end function

'' Replay one lambda's body at module level. Called at a statement boundary,
'' where a procedure could legitimately have been written by hand.
private sub hReplayLambdaBody( byval lam as FB_LAMBDA ptr )
	dim as FB_PARSERSTATE st
	dim as FB_GENSCOPE gs
	dim as string text
	dim as integer firstline = any
	dim as string kw = hKeyword( lam->kindtk )

	'' NOTE the space before the header. genFlattenTokens( ) separates tokens
	'' but does not lead with one, so without it a calling convention would be
	'' pasted onto the name -- 'Lt_0003cdecl( ... )'. Harmless when the header
	'' starts with '(', which is why it went unnoticed until a cdecl lambda.
	if( lam->clo ) then
		'' capturing: a MEMBER of the closure struct, opened with one BYREF
		'' alias per capture so the captured names resolve inside the body with
		'' no rewriting of the body itself.
		''
		'' The aliases are what make this safe. The alternative -- substituting
		'' '*this.__cap_x' for every 'x' in the captured tokens -- would also
		'' rewrite a LOCAL named x declared inside the lambda, silently
		'' redirecting it to the capture. With a real declaration, FreeBASIC's
		'' own scoping decides, and a colliding local is a duplicate-definition
		'' error the author can see.
		''
		'' typeof( ) avoids needing the captured type as text a second time, and
		'' works for UDTs, strings and containers alike -- measured.
		text = hHeaderLineMark( lam ) + _
		       kw + " " + *symbGetName( lam->clo ) + "." + FB_INVOKE_NAME + " " + _
		       genFlattenTokens( lam->hdrhead, firstline ) + _
		       hCaptureAliases( lam ) + hBodyText( lam )
	else
		'' PRIVATE: nothing outside this module can name a lambda, and a
		'' public one collides at link time when its name is not unique to
		'' the module.  hModuleTag( ) hashes env.inf.name, which is the
		'' HEADER's name when the lambda sits in a generic body declared in
		'' one -- a replay parses in the generic's own file -- so two modules
		'' instantiating it the same way produced the same name:
		''     multiple definition of `L51B1FEBCEBAAF5CD_LT_0003'
		'' Module-private like a generic instantiation's procedures.  The
		'' prototype stays a plain 'declare': a PRIVATE body completes it.
		text = hHeaderLineMark( lam ) + "private " + _
		       kw + " " + *symbGetName( lam->sym ) + " " + _
		       genFlattenTokens( lam->hdrhead, firstline ) + hBodyText( lam )
	end if


	'' hidelocals = FALSE: this replay parses a BODY, and its own locals and
	'' parameters must shadow normally. See genEnterGlobalScope( ).
	'' A lambda written inside a generic needs that instantiation's type
	'' parameters. Normally it is drained while that replay is still running
	'' and the namespace is already nested; if it outlived the replay -- a
	'' generic TYPE body is parsed by cTypeDecl( ), which has no statement
	'' boundary to drain at -- and is drained from module level instead,
	'' re-nest the namespace here. Never on top of a DIFFERENT instantiation:
	'' lambdaDrainBodies( ) only calls this from the lambda's own context or
	'' from outside every generic.
	''
	'' BEFORE genEnterGlobalScope( ), not after: that is the order the normal
	'' path runs in (hReplayProcBody nests, then this enters global scope), so
	'' the instance namespace is visible to LOOKUPS while the CURRENT namespace
	'' is the global one. Nesting afterwards made the instance namespace the
	'' current one, the body was defined as a C++-mangled member of it, and the
	'' global prototype the call site points at was never defined:
	''     undefined reference to `..._LT_0003'
	dim as integer nested = FALSE
	if( (lam->instns <> NULL) andalso (lam->instns <> genCurrentInstNamespc( )) ) then
		symbNestBegin( lam->instns, FALSE )
		nested = TRUE
	end if

	genEnterGlobalScope( gs, NULL, FALSE, lam->declns, lam->sitetypes )

	lambdactx.inreplay += 1
	if( genReplayBegin( st, text, lam->srcline, lam->srcfile ) ) then
		cProgram( )
		genReplayEnd( st )
	end if
	lambdactx.inreplay -= 1

	genLeaveGlobalScope( gs )

	if( nested ) then
		symbNestEnd( FALSE )
	end if
end sub

'' TRUE while a lambda header or closure declaration is being replayed: a
'' statement boundary reached inside it is not a real one, and nothing may be
'' drained there.  See FB_LAMBDACTX.inheader.
function lambdaInHeaderReplay( ) as integer
	function = (lambdactx.inheader > 0)
end function

private function hIsDrainableHere _
	( _
		byval lam as FB_LAMBDA ptr, _
		byval curns as FBSYMBOL ptr _
	) as integer

	'' outside every generic: anything goes, hReplayLambdaBody( ) restores a
	'' generic lambda's own namespace itself
	if( curns = NULL ) then
		return TRUE
	end if

	'' inside an instantiation: only that instantiation's own lambdas
	function = (lam->instns = curns)
end function

'' Replay every lambda body owed. Safe at any module-level statement boundary,
'' and cheap when there is nothing to do, which is the common case.
sub lambdaDrainBodies( )
	if( lambdactx.pending = 0 ) then
		exit sub
	end if

	'' never from inside a replay -- see FB_LAMBDACTX.inreplay
	if( lambdactx.inreplay > 0 ) then
		exit sub
	end if

	'' a replayed body may itself contain lambdas, which queue more work; the
	'' loop below handles that rather than re-entering here
	if( lambdactx.draining ) then
		exit sub
	end if

	lambdactx.draining = TRUE

	'' Which pending bodies may be parsed at THIS boundary.
	''
	'' A generic body replay runs cProgram( ), whose statement boundaries call
	'' here too -- with the instantiation's namespace nested and its type
	'' parameters visible. Only lambdas written inside that same instantiation
	'' belong there. Any other pending lambda waits for its own context, at the
	'' latest the module-level boundary right after the replay, where no
	'' instantiation is current. Draining it inside the foreign one let 'T'
	'' shadow a lambda parameter 't' (FreeBASIC is case-insensitive): the
	'' body silently computed len( T ), or failed with "Variable not declared".
	dim as FBSYMBOL ptr curns = genCurrentInstNamespc( )

	do
		'' not once the compile is being abandoned: a replay cut off there
		'' left its procedure open (see genDrainProcBodies)
		if( fbShouldContinue( ) = FALSE ) then
			exit do
		end if

		dim as FB_LAMBDA ptr p = listGetHead( @lambdactx.list )
		dim as integer didwork = FALSE

		while( p )
			if( (p->done = FALSE) andalso hIsDrainableHere( p, curns ) ) then
				p->done = TRUE
				lambdactx.pending -= 1
				didwork = TRUE

				hReplayLambdaBody( p )

				'' the replay may have appended entries, so restart the walk
				'' rather than trusting the node we are standing on
				exit while
			end if
			p = listGetNext( p )
		wend

		if( didwork = FALSE ) then
			exit do
		end if
	loop

	lambdactx.draining = FALSE
end sub

'' CaptureList  =  '[' ( (BYVAL|BYREF) Identifier (',' ...)* )? ']' .
''
'' Sits between the keyword and the parameter list, where nothing may legally
'' appear today, so there is no ambiguity with array indexing.
''
'' EVERY CAPTURE CARRIES AN EXPLICIT MODE. No default, no bare '[ total ]', no
'' C++-style '[&]' / '[=]' wildcards. In a language with manual lifetimes the
'' mode is the lifetime question, and inferring it is how a closure ends up
'' holding a reference to a destroyed frame. An EMPTY list is allowed and means
'' the same as no list, so a capture can be deleted without re-punctuating.
private function hCaptureList( byval lam as FB_LAMBDA ptr ) as integer
	dim as FB_TOKEN tk = any
	dim as FB_TKCLASS tc = any
	dim as FBSYMCHAIN ptr chain_ = any

	'' '['
	lexSkipToken( LAMTOK_FLAGS )

	if( lexGetToken( LAMTOK_FLAGS ) = CHAR_RBRACKET ) then
		lexSkipToken( LAMTOK_FLAGS )
		return TRUE
	end if

	do
		if( lam->capcount >= LAMBDA_MAXCAPTURES ) then
			errReport( FB_ERRMSG_TOOMANYCAPTURES )
			return FALSE
		end if

		dim as integer isref = any

		select case lexGetToken( LAMTOK_FLAGS )
		case FB_TK_BYVAL
			isref = FALSE
		case FB_TK_BYREF
			isref = TRUE
		case else
			errReport( FB_ERRMSG_CAPTURENEEDSMODE )
			return FALSE
		end select
		lexSkipToken( LAMTOK_FLAGS )

		if( lexGetClass( ) <> FB_TKCLASS_IDENTIFIER ) then
			errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
			return FALSE
		end if

		with lam->caps( lam->capcount )
			.id = *lexGetText( )
			.isref = isref

			'' Resolved HERE, at the expression, which is the only place the
			'' captured variable is in scope: the closure struct and its
			'' __FBINVOKE are built at module level, where it is not.
			chain_ = symbLookup( lexGetText( ), tk, tc )
			if( chain_ = NULL ) then
				errReportEx( FB_ERRMSG_CAPTUREUNDECLARED, .id )
				return FALSE
			end if
			.sym = chain_->sym
			if( .sym = NULL ) then
				errReportEx( FB_ERRMSG_CAPTUREUNDECLARED, .id )
				return FALSE
			end if
			if( symbIsVar( .sym ) = FALSE ) then
				errReportEx( FB_ERRMSG_CAPTUREUNDECLARED, .id )
				return FALSE
			end if

			'' An array has no single value to copy and no reference form to
			'' point at: what identifies it is its DESCRIPTOR, which a capture
			'' field built from the element type cannot hold. Refused HERE, at
			'' the capture list, because the failure otherwise surfaced much
			'' later and elsewhere -- inside the closure's own instantiation,
			'' as "error 72: Array not dimensioned" against a generic the user
			'' never wrote. Capture a container instead: FB.Array( of T ) is a
			'' struct and captures like any other value.
			if( symbIsArray( .sym ) ) then
				errReportEx( FB_ERRMSG_CAPTUREISARRAY, .id )
				return FALSE
			end if

			.fld = "__cap_" & .id
		end with

		lam->capcount += 1
		lexSkipToken( LAMTOK_FLAGS )

		if( lexGetToken( LAMTOK_FLAGS ) <> CHAR_COMMA ) then
			exit do
		end if
		lexSkipToken( LAMTOK_FLAGS )
	loop

	if( lexGetToken( LAMTOK_FLAGS ) <> CHAR_RBRACKET ) then
		errReport( FB_ERRMSG_EXPECTEDRBRACKET )
		return FALSE
	end if
	lexSkipToken( LAMTOK_FLAGS )

	function = TRUE
end function

'' Build the closure struct, at module level, as replayed source.
''
''     type <Clo>
''         as <T> ptr __cap_total      '' BYREF -- a pointer to the caller's local
''         as <T>     __cap_base       '' BYVAL -- a copy taken at evaluation
''         declare <kind> __FBINVOKE <header>
''     end type
''
'' Hoisted to module level because a UDT declared inside a scope may not have
'' member procedures (hDisallowNestedClasses), and __FBINVOKE is one. That is
'' deviation D1, already carried by the generics work: the closure TYPE outlives
'' the scope that named it.
''
'' The field types come from symbTypeToStr( ) on the captured symbol, because the
'' hoisted declaration cannot name the types of locals that are not in scope
'' there -- 'typeof( total )' would not resolve at module level.
'' '__C0', '__C1', ... -- a closure's own capture-type placeholders.
''
'' A closure written inside ANOTHER closure's body is built while that one's
'' instantiation is being replayed, so the enclosing instance namespace holds
'' the outer closure's placeholders next to any real type parameters. They are
'' internal -- user code never names them, and the capture aliases are declared
'' through 'typeof', not through them -- and passing them on would collide with
'' the inner closure's own: "error 334: Duplicated type parameter, __C0".
private function hIsClosurePlaceholder( byval id as const zstring ptr ) as integer
	if( len( *id ) < 4 ) then
		return FALSE
	end if
	if( ucase( left( *id, 3 ) ) <> "__C" ) then
		return FALSE
	end if
	for i as integer = 3 to len( *id ) - 1
		select case (*id)[i]
		case asc( "0" ) to asc( "9" )
		case else
			return FALSE
		end select
	next
	function = TRUE
end function

private function hBuildClosure _
	( _
		byval lam as FB_LAMBDA ptr, _
		byref cloid as zstring, _
		byref hdr as string _
	) as integer

	dim as FB_PARSERSTATE st
	dim as FB_GENSCOPE gs
	dim as string text
	dim as string kw = hKeyword( lam->kindtk )
	dim as integer argdtype( )
	dim as FBSYMBOL ptr argsubtype( )

	'' The ENCLOSING instantiation's type parameters, when the lambda is written
	'' inside a generic body.
	''
	'' The closure is a generic of its own and is replayed in its OWN
	'' instantiation's namespace, where the outer generic's 'T' does not exist:
	''     function F( of T )( byref a as T ) as long
	''         var q = sub[ byref k ]( byval x as T ) ...
	''         -- error 59: Illegal specification, at parameter 1 (x)
	'' and 'T' in the body was "Variable not declared". So the closure takes
	'' them as extra type parameters, under the SAME names, bound to the same
	'' types -- the lambda's header and body then mean exactly what they meant
	'' where they were written, with no rewriting and no namespace juggling.
	''
	'' The instance namespace holds one TYPEDEF per type parameter, bound by
	'' genInstantiateType( ) / genInstantiateProc( ) in declaration order; a
	'' generic body cannot add typedefs of its own to it.
	dim as integer outercount = 0
	dim as FBSYMBOL ptr outer( )
	if( lam->instns ) then
		dim as FBSYMBOL ptr it = symbGetNamespaceTbHead( lam->instns )
		while( it )
			if( symbIsTypedef( it ) andalso (hIsClosurePlaceholder( symbGetName( it ) ) = FALSE) ) then
				redim preserve outer( 0 to outercount )
				outer( outercount ) = it
				outercount += 1
			end if
			it = it->next
		wend
	end if

	dim as integer argcount = lam->capcount + outercount
	redim argdtype( 0 to argcount-1 )
	redim argsubtype( 0 to argcount-1 )

	'' '__C0, __C1, ..., T, F' -- the placeholders, then the outer names
	dim as string params
	for i as integer = 0 to lam->capcount-1
		if( i > 0 ) then
			params += ", "
		end if
		params += "__C" & i
	next
	for i as integer = 0 to outercount-1
		params += ", " + *symbGetName( outer( i ) )
	next

	'' The closure is declared as a GENERIC, with one type parameter per
	'' capture, and then instantiated with the captured symbols' real types.
	''
	'' That is the whole point: genInstantiateType( ) takes dtype/subtype
	'' ARRAYS, so the capture types never have to be written as text. Naming
	'' them was the previous approach and it could not express a container --
	'' symbTypeToStr( ) prints a generic instantiation as its mangled internal
	'' name, which is not an identifier:
	''
	''     dim a as Array( of long )
	''     var c = sub[ byref a ]( ) ...   '' error 14: Expected identifier, found '$'
	''
	'' The declaration below mentions only the placeholders, so it is always
	'' valid source whatever is captured.
	text = "type " + cloid + "( of " + params + " )" + LFCHAR

	for i as integer = 0 to lam->capcount-1
		with lam->caps( i )
			if( .isref ) then
				text += "as __C" & i & " ptr " + .fld + LFCHAR
			else
				text += "as __C" & i & " " + .fld + LFCHAR
			end if
		end with
	next

	'' the header's own line, for an error in it (the struct's other lines have
	'' none in the source; they are never wrong)
	text += hHeaderLineMark( lam ) + "declare " + kw + " " + FB_INVOKE_NAME + " " + hdr + LFCHAR
	text += "end type" + LFCHAR

	'' The member body goes in the SAME replay, as an out-of-line body of the
	'' generic. The generics machinery then owns it -- captured with the
	'' generic, replayed once per instantiation -- so lambdas no longer queue
	'' capturing bodies on their own pending list at all.  The capture keeps the
	'' lines the marks below give it, and genFlattenTokens( ) puts them back.
	''
	'' One BYREF alias per capture, so the body is replayed unchanged and
	'' FreeBASIC's own scoping decides what a colliding local means.
	text += hHeaderLineMark( lam ) + _
	        kw + " " + cloid + "( of " + params + " )." + FB_INVOKE_NAME + " " + hdr + _
	        hCaptureAliases( lam ) + hBodyText( lam )

	genEnterGlobalScope( gs, NULL, TRUE, lam->declns, lam->sitetypes )

	'' see the note in cLambdaExpr: widen the top entry, never empty the stack
	dim as FB_CMPSTMTSTK ptr stk = stackGetTOS( @parser.stmt.stk )
	dim as integer savedmask = 0
	if( stk ) then
		savedmask = stk->allowmask
		stk->allowmask = -1
	end if

	env.includerec += 1
	lambdactx.inreplay += 1
	lambdactx.inheader += 1
	if( genReplayBegin( st, text, lam->srcline, lam->srcfile ) ) then
		cProgram( )
		genReplayEnd( st )
	end if
	lambdactx.inheader -= 1
	lambdactx.inreplay -= 1
	env.includerec -= 1

	if( stk ) then
		stk->allowmask = savedmask
	end if
	genLeaveGlobalScope( gs )

	dim as FBSYMBOL ptr gensym = symbLookupByNameAndClass( @symbGetGlobalNamespc( ), _
	                             cloid, FB_SYMBCLASS_GENERIC, FALSE )
	if( gensym = NULL ) then
		return FALSE
	end if

	'' The closure generic lives in the global namespace, but its INVOKE body is
	'' the lambda's, written in lam->declns: its replays must see that one.
	gensym->gen.lexns = lam->declns
	gensym->gen.sitetypes = lam->sitetypes

	'' Instantiate it with the captured variables' ACTUAL types, taken straight
	'' off their symbols -- never named, never printed, never re-parsed.
	for i as integer = 0 to lam->capcount-1
		argdtype( i ) = symbGetFullType( lam->caps( i ).sym )
		argsubtype( i ) = symbGetSubtype( lam->caps( i ).sym )
	next

	'' ...and the outer type parameters with the types they are bound to here
	for i as integer = 0 to outercount-1
		argdtype( lam->capcount + i ) = symbGetFullType( outer( i ) )
		argsubtype( lam->capcount + i ) = symbGetSubtype( outer( i ) )
	next

	genEnterGlobalScope( gs, NULL, TRUE, lam->declns, lam->sitetypes )
	lam->clo = genInstantiateType( gensym, argdtype(), argsubtype(), argcount )
	genLeaveGlobalScope( gs )

	if( lam->clo = NULL ) then
		return FALSE
	end if

	lam->clo->attrib or= FB_SYMBATTRIB_CLOSURE
	function = TRUE
end function

'' LambdaExpr  =  SUB|FUNCTION '(' ParamList? ')' (AS SymbolType)? Body
''                END SUB|FUNCTION .
''
'' On entry the current token is SUB or FUNCTION.
function cLambdaExpr( ) as ASTNODE ptr
	dim as FB_LAMBDA ptr lam = any
	dim as FB_PARSERSTATE st
	dim as FB_GENSCOPE gs
	dim as integer firstline = any, kindtk = any, startline = any
	dim as string text, kw
	dim as zstring * FB_MAXNAMELEN+1 id
	dim as FBSYMBOL ptr sym = any

	function = NULL

	kindtk = lexGetToken( )
	startline = lexLineNum( )

	if( lambdactx.inited = FALSE ) then
		listInit( @lambdactx.list, 16, len( FB_LAMBDA ), LIST_FLAGS_NOCLEAR )
		lambdactx.inited = TRUE
	end if

	lam = listNewNode( @lambdactx.list )
	lam->sym     = NULL
	lam->kindtk  = kindtk
	lam->hdrhead = NULL
	lam->hdrtail = NULL
	lam->tokhead = NULL
	lam->toktail = NULL
	lam->srcline = startline
	lam->done    = TRUE
	lam->instns  = genCurrentInstNamespc( )
	lam->declns  = symbGetCurrentNamespc( )
	lam->sitetypes = symbNewSiteTypes( )
	lam->clo     = NULL
	lam->capcount = 0
	lam->srcfile = ZstrAllocate( len( env.inf.name ) )
	*lam->srcfile = env.inf.name

	'' SUB|FUNCTION
	lexSkipToken( LAMTOK_FLAGS )

	'' CaptureList?
	dim as integer iscapturing = FALSE
	if( lexGetToken( LAMTOK_FLAGS ) = CHAR_LBRACKET ) then
		if( hCaptureList( lam ) = FALSE ) then
			return NULL
		end if

		'' An EMPTY list is the non-capturing form, not a closure with no
		'' captures: a closure struct with no fields is refused outright by
		'' FreeBASIC ('error 256: An ENUM, TYPE or UNION cannot be empty'), and
		'' 'sub[ ]( ... )' should mean exactly what 'sub( ... )' means anyway.
		iscapturing = (lam->capcount > 0)
	end if

	if( hCaptureLambdaHeader( lam ) = FALSE ) then
		return NULL
	end if
	if( hCaptureLambdaBody( lam ) = FALSE ) then
		return NULL
	end if

	'' A deterministic, unique name. symbUniqueId( TRUE ) -- the argument asks
	'' for a name that is legal FreeBASIC, which matters because this one is
	'' pasted into source text and re-parsed rather than only ever being a
	'' symbol.
	id = "L" + hModuleTag( ) + "_" + *symbUniqueId( TRUE )
	kw = hKeyword( kindtk )

	'' ------------------------------------------------------------ capturing
	if( iscapturing ) then
		'' A closure has state and a procedure pointer has nowhere to put it, so
		'' the conversion does not exist. Reported HERE, against the expected
		'' type, because the fallback is 'error 24: Invalid data types', which is
		'' true but never mentions the capture that caused it.
		''
		'' parser.ctx_dtype is the target's type during an initializer or an
		'' assignment, which is where this is written in practice:
		''     dim f as Fn = function[ byval bias ]( ... )
		if( typeGetDtAndPtrOnly( parser.ctx_dtype ) = typeAddrOf( FB_DATATYPE_FUNCTION ) ) then
			errReport( FB_ERRMSG_CLOSURETOPROCPTR )
		end if

		dim as string hdr = genFlattenTokens( lam->hdrhead, firstline )

		if( hBuildClosure( lam, id, hdr ) = FALSE ) then
			return NULL
		end if

		'' NOT queued on the lambda pending list: the body is an out-of-line
		'' member of the synthesised generic, so the generics machinery owns its
		'' replay -- captured with the generic and replayed once per
		'' instantiation. lam->done stays TRUE.

		'' The value of the expression is a closure OBJECT living in the
		'' enclosing scope -- no allocation, destroyed with the frame.
		''
		'' symbAddImplicitVar, not a temp: a temp dies at the end of the
		'' statement, and 'var f = sub[ ... ]' has to outlive that.
		dim as FBSYMBOL ptr tmp = symbAddImplicitVar( FB_DATATYPE_STRUCT, lam->clo, 0 )
		if( tmp = NULL ) then
			return NULL
		end if

		'' The symbol alone is not enough. Under the C backend a local is
		'' emitted from its DECL node, so without this the generated C used the
		'' temp without declaring it:
		''     error: 'TMP$3$1' undeclared (first use in this function)
		''
		'' These astAdd( )s run in the MIDDLE of the statement being parsed,
		'' and an astAdd( ) normally flushes the dtor list -- that is, the
		'' temporaries of everything parsed so far in this statement.  A
		'' temporary with a destructor in an earlier argument was then
		'' destroyed HERE, before the call that fills it, and never after it:
		''     Use( src.Val_, function[ byval k ]( ... ) ... )
		'' called Cutie's destructor on uninitialised stack -- a heap
		'' corruption (0xC0000374) on gas64 and gcc -O 2, a leak with luck.
		'' Those temporaries belong to the end of the statement; leave them
		'' registered.
		dim as integer savedflush = ast.flushdtorlist
		ast.flushdtorlist = FALSE

		astAdd( astNewDECL( tmp, TRUE ) )

		'' Fill the captures. These are emitted BEFORE the statement being
		'' parsed, which is where they belong: a BYVAL capture is a snapshot
		'' taken when the lambda expression is evaluated.
		for i as integer = 0 to lam->capcount-1
			with lam->caps( i )
				dim as FBSYMBOL ptr fld = symbLookupByNameAndClass( lam->clo, _
				                          .fld, FB_SYMBCLASS_FIELD, FALSE )
				if( fld = NULL ) then
					ast.flushdtorlist = savedflush
					return NULL
				end if

				dim as ASTNODE ptr dst = astBuildVarField( tmp, fld )
				dim as ASTNODE ptr src = any

				'' A BYREF parameter, a BYREF alias ('dim byref as T r = v')
				'' and an imported symbol are all held as a POINTER to the real
				'' storage, and reading one means dereferencing it first -- the
				'' same test astBuildVarField( ) makes just above. Taking the
				'' symbol at face value captured the pointer instead of what it
				'' points at:
				''   BYVAL: the field has the base type, so the store was an
				''          "Implicit conversion" of a pointer and the value came
				''          out wrong (the capture never landed at all);
				''   BYREF: ADDROF over a symbol that IS already the address gave
				''          the address of the PARAMETER SLOT -- "Suspicious
				''          pointer assignment", garbage on read, and writes that
				''          never reached the caller's variable.
				if( symbIsParamVarByRef( .sym ) orelse symbIsImport( .sym ) orelse symbIsRef( .sym ) ) then
					'' the pointer the symbol holds IS the address of the
					'' variable, so BYREF wants it as-is and BYVAL wants its target
					src = astNewVAR( .sym, , typeAddrOf( symbGetFullType( .sym ) ), symbGetSubtype( .sym ) )
					if( .isref = FALSE ) then
						src = astNewDEREF( src )
					end if
				elseif( .isref ) then
					src = astNewADDROF( astNewVAR( .sym ) )
				else
					src = astNewVAR( .sym )
				end if

				astAdd( astNewASSIGN( dst, src ) )
			end with
		next

		ast.flushdtorlist = savedflush

		return astNewVAR( tmp )
	end if

	'' -------------------------------------------------------- non-capturing

	'' Replay the HEADER now, as a declaration, so this expression has a real
	'' FBSYMBOL to take the address of. The body cannot be parsed here -- there
	'' is already a procedure open -- so only the prototype is created.
	text = hHeaderLineMark( lam ) + "declare " + kw + " " + id + " " + _
	       genFlattenTokens( lam->hdrhead, firstline )

	'' hidelocals = TRUE: a DECLARATION replay creates no locals of its own, and
	'' the call site's locals must not be visible to it.
	genEnterGlobalScope( gs, NULL, TRUE, lam->declns, lam->sitetypes )

	'' genEnterGlobalScope( ) moves the PARSE to module level, but the
	'' compound-statement stack still holds whatever is open at the call site --
	'' the enclosing SUB, an IF, a FOR. cProcDecl( ) gates on that stack through
	'' cCompStmtIsAllowed( ), so a replayed declaration is refused with
	'' 'error 96: Illegal inside a compound statement or scoped block'.
	''
	'' Widening the TOP entry's allowmask, NOT setting stk.tos to NULL.
	'' cCompStmtIsAllowed( ) only ever inspects the top, so this is enough -- and
	'' emptying the stack is actively wrong: with tos = NULL the next push reuses
	'' the first node and OVERWRITES the enclosing SUB's entry. A bare 'declare'
	'' pushes nothing so it never showed, but the closure replay's
	'' 'type ... end type' does, and every statement after the lambda then failed
	'' with 'error 61: Illegal inside functions'.
	dim as FB_CMPSTMTSTK ptr stk = stackGetTOS( @parser.stmt.stk )
	dim as integer savedmask = 0
	if( stk ) then
		savedmask = stk->allowmask
		stk->allowmask = -1
	end if

	env.includerec += 1
	lambdactx.inreplay += 1
	lambdactx.inheader += 1
	if( genReplayBegin( st, text, startline, lam->srcfile ) ) then
		cProgram( )
		genReplayEnd( st )
	end if
	lambdactx.inheader -= 1
	lambdactx.inreplay -= 1
	env.includerec -= 1

	if( stk ) then
		stk->allowmask = savedmask
	end if

	genLeaveGlobalScope( gs )

	'' preservecase = FALSE: symbols are stored up-cased unless explicitly asked
	'' otherwise, and the replayed 'declare' did not ask. Looking the name back
	'' up case-sensitively finds nothing -- measured, not assumed.
	sym = symbLookupByNameAndClass( @symbGetGlobalNamespc( ), id, _
	                                FB_SYMBCLASS_PROC, FALSE )
	if( sym = NULL ) then
		'' the header did not parse; it has already been diagnosed
		return NULL
	end if

	lam->sym = sym
	lam->done = FALSE
	lambdactx.pending += 1

	'' '@proc' -- astNewVAR( ) manufactures the procptr subtype through
	'' symbAddProcPtrFromFunction( ), so the result is type-identical to what
	'' '@myproc' produces and matches any procptr with the same signature.
	function = astBuildProcAddrof( sym )
end function
