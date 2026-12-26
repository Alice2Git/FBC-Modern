'' STATIC IF și STATIC FOR EACH, plus HASATTR, ATTROF, ISSAME și FIELDOF
''
''     static for each v in enumof( E )
''         static if hasattr( v, Text ) then
''             if( x = v.Value ) then return attrof( v, Text ).Value
''         end if
''     next
''
''     static for each f in fieldsof( T )
''         static if hasattr( f, IniKey ) then
''             IniGet( ini, attrof( f, IniKey ).Key, fieldof( x, f ) )
''         end if
''     next
''
'' Sunt instrucțiuni ale parserului, nu directive: corpul unui generic trece prin
'' preprocesor o singură dată, la declarare, când T nu e legat. Captura
'' genericului le păstrează ca tokens, deci se execută la fiecare instanțiere.
''
'' STATIC IF nu reia nimic: tokens din ramurile nealese se sar, iar ramura aleasă
'' se parsează pe loc, fără scope propriu, ca la #if.
''
'' STATIC FOR EACH capturează corpul și îl reia pentru fiecare valoare sau câmp, ca pe un
'' corp de generic, dar în procedura curentă. Variabila buclei e un simbol
'' obișnuit din scope-ul iterației (un CONST cu FB_SYMBSTATS_REFLECTVAR), deci
'' regulile de vizibilitate sunt cele ale limbajului.
''
'' Niciun cuvânt nou nu e rezervat: 'enumof' și 'fieldsof' contează doar după IN, iar
'' HASATTR, ATTROF, ISSAME și FIELDOF doar urmate de '(' și doar dacă nu există un
'' simbol cu numele acela.
''
'' chng: dec/2026 written

#include once "fb.bi"
#include once "fbint.bi"
#include once "parser.bi"
#include once "ast.bi"

'' ca la captura genericelor: textul se dă înapoi lexerului
#define SCAN_FLAGS (LEXCHECK_NOSUFFIX or LEXCHECK_NOQUOTES)

'' ---- parcurgerea unui bloc fără parsare ----

type SCANNER
	atstart     as integer              '' aici poate începe o instrucțiune
	prevtk      as integer              '' ultimele două tokens, pentru lambdaOpensHere( )
	prevprevtk  as integer
	lambdas     as integer              '' lambda-uri deschise
	inproc      as integer              '' END SUB încheie procedura din jur
	record      as integer              '' se păstrează tokens?
	head        as FB_GENTOK ptr
	tail        as FB_GENTOK ptr
end type

private sub hScanInit( byref sc as SCANNER, byval record as integer )
	sc.atstart = TRUE
	sc.prevtk = INVALID
	sc.prevprevtk = INVALID
	sc.lambdas = 0
	sc.inproc = (fbIsModLevel( ) = FALSE)
	sc.record = record
	sc.head = NULL
	sc.tail = NULL
end sub

'' Trece de tokenul curent.
private sub hScanToken( byref sc as SCANNER )
	dim as integer tk = lexGetToken( SCAN_FLAGS )

	select case as const tk
	case FB_TK_EOL, FB_TK_STMTSEP, FB_TK_THEN, FB_TK_ELSE
		sc.atstart = TRUE
	case FB_TK_STATIC
		'' 'static if', 'static for each': începutul rămâne valabil
	case else
		sc.atstart = FALSE
	end select

	sc.prevprevtk = sc.prevtk
	sc.prevtk = tk

	if( sc.record ) then
		genAddToken( sc.head, sc.tail, lexGetReplayText( ), lexLineNum( ) )
	end if
	lexSkipToken( SCAN_FLAGS )
end sub

'' Comentariile și lambda-urile, tratate la fel de cele două parcurgeri. TRUE dacă
'' tokenul a fost consumat; 'stop' dacă aici se termină procedura din jur.
private function hScanCommon( byref sc as SCANNER, byref stop_ as integer ) as integer
	function = FALSE
	stop_ = FALSE

	select case as const lexGetToken( SCAN_FLAGS )
	case FB_TK_EOF
		stop_ = TRUE

	'' un cuvânt cheie dintr-un comentariu nu contează
	case FB_TK_COMMENT, FB_TK_REM
		genSkipComment( )
		return TRUE

	case FB_TK_SUB, FB_TK_FUNCTION
		if( lambdaOpensHere( sc.prevtk, sc.prevprevtk, SCAN_FLAGS ) ) then
			sc.lambdas += 1
		end if

	case FB_TK_END
		select case lexGetLookAhead( 1, SCAN_FLAGS )
		case FB_TK_SUB, FB_TK_FUNCTION
			if( sc.lambdas > 0 ) then
				sc.lambdas -= 1
			elseif( sc.inproc ) then
				stop_ = TRUE
				exit function
			end if

			'' amândouă odată: SUB|FUNCTION să nu pară început de lambda
			hScanToken( sc )
			hScanToken( sc )
			return TRUE

		case FB_TK_CONSTRUCTOR, FB_TK_DESTRUCTOR, FB_TK_OPERATOR, FB_TK_PROPERTY
			stop_ = sc.inproc
		end select
	end select
end function

'' Sare peste o ramură nealeasă: până la ELSEIF, ELSE sau END IF-ul ei, care
'' rămâne tokenul curent, sau până unde nu mai poate continua.
private sub hSkipBranch( )
	dim as SCANNER sc = any
	dim as integer depth = 0            '' IF-uri imbricate, pe mai multe rânduri
	dim as integer inif = FALSE         '' între IF și THEN
	dim as integer issingle = FALSE     '' după THEN-ul unui IF pe un singur rând
	dim as integer stop_ = any

	hScanInit( sc, FALSE )

	do
		if( hScanCommon( sc, stop_ ) ) then
			continue do
		end if
		if( stop_ ) then
			exit do
		end if

		select case as const lexGetToken( SCAN_FLAGS )
		case FB_TK_EOL
			inif = FALSE
			issingle = FALSE

		case FB_TK_IF
			if( sc.atstart ) then
				inif = TRUE
			end if

		case FB_TK_THEN
			if( inif ) then
				inif = FALSE
				select case lexGetLookAhead( 1, SCAN_FLAGS )
				case FB_TK_EOL, FB_TK_EOF, FB_TK_STMTSEP, FB_TK_COMMENT, FB_TK_REM
					depth += 1
				case else
					issingle = TRUE
				end select
			end if

		case FB_TK_ELSE, FB_TK_ELSEIF
			if( sc.atstart andalso (depth = 0) andalso (issingle = FALSE) ) then
				exit do
			end if

		case FB_TK_ENDIF
			if( issingle ) then
				issingle = FALSE
			elseif( depth = 0 ) then
				exit do
			else
				depth -= 1
			end if

		case FB_TK_END
			if( lexGetLookAhead( 1, SCAN_FLAGS ) = FB_TK_IF ) then
				if( issingle ) then
					issingle = FALSE
				elseif( depth = 0 ) then
					exit do
				else
					depth -= 1
				end if
				hScanToken( sc )
			end if
		end select

		hScanToken( sc )
	loop

	'' textul rândurilor sărite nu are ce căuta în asm (-g)
	lexCurrLineReset( )
end sub

'' Capturează corpul unui STATIC FOR EACH, până la NEXT-ul lui, care rămâne
'' tokenul curent. FALSE dacă NEXT lipsește.
private function hCaptureForBody( byref sc as SCANNER, byval record as integer ) as integer
	dim as integer depth = 0            '' FOR-uri imbricate
	dim as integer innext = FALSE       '' după un NEXT: 'next i, j' închide două
	dim as integer stop_ = any

	hScanInit( sc, record )
	function = FALSE

	do
		if( hScanCommon( sc, stop_ ) ) then
			continue do
		end if
		if( stop_ ) then
			exit do
		end if

		select case as const lexGetToken( SCAN_FLAGS )
		case FB_TK_EOL, FB_TK_STMTSEP
			innext = FALSE

		case FB_TK_FOR
			'' 'open f for input', 'exit for' nu deschid nimic
			if( sc.atstart ) then
				depth += 1
			end if

		case FB_TK_NEXT
			if( sc.atstart ) then
				if( depth = 0 ) then
					function = TRUE
					exit do
				end if
				depth -= 1
				innext = TRUE
			end if

		case CHAR_COMMA
			if( innext andalso (depth > 0) ) then
				depth -= 1
			end if
		end select

		hScanToken( sc )
	loop

	lexCurrLineReset( )
end function

'' ---- STATIC IF ----

private function hAtEol( ) as integer
	select case lexGetToken( )
	case FB_TK_EOL, FB_TK_EOF, FB_TK_STMTSEP, FB_TK_COMMENT, FB_TK_REM
		function = TRUE
	case else
		function = FALSE
	end select
end function

'' Expression THEN EOL. FALSE dacă după THEN nu se termină rândul.
private function hStaticCond( byref istrue as integer ) as integer
	dim as ASTNODE ptr expr = cExpression( )

	istrue = FALSE
	if( expr = NULL ) then
		errReport( FB_ERRMSG_EXPECTEDEXPRESSION )
		hSkipUntil( FB_TK_THEN )
	else
		if( astIsCONST( expr ) ) then
			istrue = (astConstEqZero( expr ) = FALSE)
		else
			errReport( FB_ERRMSG_EXPECTEDCONST )
		end if
		astDelTree( expr )
	end if

	if( hMatch( FB_TK_THEN, LEXCHECK_POST_SUFFIX ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDTHEN )
		hSkipUntil( FB_TK_EOL )
	end if

	if( hAtEol( ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDEOL )
		hSkipUntil( FB_TK_EOL )
		return FALSE
	end if

	function = TRUE
end function

'' La intrare tokenul curent încheie o ramură. Se oprește la începutul ramurii
'' alese, dacă mai e de ales una, altfel după END IF.
private sub hStaticBranches( byval stk as FB_CMPSTMTSTK ptr )
	do
		select case lexGetToken( )
		case FB_TK_ELSEIF
			if( stk->stat.elsecnt > 0 ) then
				errReport( FB_ERRMSG_EXPECTEDENDIF )
			end if

			lexSkipToken( LEXCHECK_POST_SUFFIX )

			'' condiția de după o ramură aleasă nu se mai evaluează
			if( stk->stat.taken = FALSE ) then
				hStaticCond( stk->stat.taken )
				if( stk->stat.taken ) then
					exit sub
				end if
			end if

		case FB_TK_ELSE
			if( stk->stat.elsecnt > 0 ) then
				errReport( FB_ERRMSG_EXPECTEDENDIF )
			end if
			stk->stat.elsecnt += 1

			lexSkipToken( LEXCHECK_POST_SUFFIX )

			if( stk->stat.taken = FALSE ) then
				stk->stat.taken = TRUE
				if( hAtEol( ) = FALSE ) then
					cStatement( )
				end if
				exit sub
			end if

		case FB_TK_END, FB_TK_ENDIF
			'' END IF, nu sfârșitul procedurii
			if( lexGetToken( ) = FB_TK_END ) then
				if( lexGetLookAhead( 1 ) <> FB_TK_IF ) then
					errReport( FB_ERRMSG_EXPECTEDENDIF )
					cCompStmtPop( stk )
					'' error recovery: END SUB încheie totuși procedura
					cStatement( )
					exit sub
				end if
				lexSkipToken( LEXCHECK_POST_SUFFIX )
			end if
			lexSkipToken( LEXCHECK_POST_SUFFIX )
			cCompStmtPop( stk )
			exit sub

		case else
			errReport( FB_ERRMSG_EXPECTEDENDIF )
			cCompStmtPop( stk )
			exit sub
		end select

		hSkipBranch( )
	loop
end sub

'' StaticIfStmt  =  STATIC IF ConstExpression THEN EOL
''                  (ELSEIF ConstExpression THEN EOL)* (ELSE)? END IF .
private sub cStaticIfBegin( )
	'' și la nivel de modul, și într-un NAMESPACE
	if( cCompStmtIsAllowed( FB_CMPSTMT_MASK_DECL or FB_CMPSTMT_MASK_CODE ) = FALSE ) then
		hSkipCompound( FB_TK_IF )
		exit sub
	end if

	'' STATIC IF
	lexSkipToken( LEXCHECK_POST_SUFFIX )
	lexSkipToken( LEXCHECK_POST_SUFFIX )

	dim as integer istrue = any
	if( hStaticCond( istrue ) = FALSE ) then
		exit sub
	end if

	'' ramura aleasă poate conține tot ce se putea scrie în jurul ei
	dim as FB_CMPSTMT_MASK mask = FB_CMPSTMT_MASK_ALL
	dim as FB_CMPSTMTSTK ptr outer = stackGetTOS( @parser.stmt.stk )
	if( outer ) then
		mask = outer->allowmask
	end if

	dim as FB_CMPSTMTSTK ptr stk = cCompStmtPush( FB_TK_STATIC, mask )
	stk->stat.isfor = FALSE
	stk->stat.taken = istrue
	stk->stat.elsecnt = 0

	if( istrue = FALSE ) then
		hSkipBranch( )
		hStaticBranches( stk )
	end if
end sub

'' ELSE, ELSEIF sau END IF al unui STATIC IF, după ramura aleasă. FALSE dacă
'' tokenul e al altei instrucțiuni.
function cStaticIfNext( ) as integer
	dim as FB_CMPSTMTSTK ptr stk = stackGetTOS( @parser.stmt.stk )

	if( stk = NULL ) then
		return FALSE
	end if
	if( (stk->id <> FB_TK_STATIC) orelse stk->stat.isfor ) then
		return FALSE
	end if

	hStaticBranches( stk )
	function = TRUE
end function

'' ---- STATIC FOR EACH ----

'' Ce parcurge bucla: constantele unui ENUM sau câmpurile unui TYPE.
type REFLECTLIST
	count       as integer
	size        as integer
	syms        as FBSYMBOL ptr ptr
end type

'' bucle STATIC FOR EACH peste câmpuri, în curs
dim shared as integer fieldloops

private sub hListAdd( byref list as REFLECTLIST, byval sym as FBSYMBOL ptr )
	if( list.count = list.size ) then
		list.size = iif( list.size = 0, 16, list.size * 2 )
		list.syms = xreallocate( list.syms, list.size * sizeof( FBSYMBOL ptr ) )
	end if
	list.syms[list.count] = sym
	list.count += 1
end sub

'' Prima constantă a unui ENUM, de la 'sym' încolo.
''
'' După subtype, nu după tabelă: constantele unui ENUM dintr-un bloc EXTERN stau
'' în namespace-ul din jur.
private function hNextEnumElm( byval sym as FBSYMBOL ptr, byval e as FBSYMBOL ptr ) as FBSYMBOL ptr
	while( sym )
		if( symbIsConst( sym ) ) then
			if( (symbGetType( sym ) = FB_DATATYPE_ENUM) andalso (symbGetSubtype( sym ) = e) ) then
				exit while
			end if
		end if
		sym = sym->next
	wend
	function = sym
end function

private sub hListEnum( byref list as REFLECTLIST, byval e as FBSYMBOL ptr )
	dim as FBSYMBOL ptr elm = symbGetEnumSymbTbHead( e )
	if( elm = NULL ) then
		elm = e->next
	end if

	for i as integer = 1 to symbGetEnumElements( e )
		elm = hNextEnumElm( elm, e )
		if( elm = NULL ) then
			exit for
		end if
		hListAdd( list, elm )
		elm = elm->next
	next
end sub

'' Câmpurile lui 'udt' la care codul de aici are acces, în ordinea declarării;
'' cu 'withbase', întâi cele moștenite.
''
'' Un câmp la care nu are acces, dar cu un atribut din program, e o eroare:
'' altfel ar lipsi în tăcere din ce face bucla. FALSE dacă a fost una.
private function hListFields _
	( _
		byref list as REFLECTLIST, _
		byval udt as FBSYMBOL ptr, _
		byval withbase as integer, _
		byval forline as integer _
	) as integer

	function = TRUE

	if( withbase andalso (udt->udt.base <> NULL) ) then
		if( hListFields( list, symbGetSubtype( udt->udt.base ), TRUE, forline ) = FALSE ) then
			function = FALSE
		end if
	end if

	dim as FBSYMBOL ptr fld = symbUdtGetFirstField( udt )
	while( fld )
		'' fără descriptorul unui tablou dinamic și fără câmpurile adăugate de
		'' compilator, 'base$' și 'vptr$'
		if( ((fld->attrib and FB_SYMBATTRIB_DESCRIPTOR) = 0) andalso _
		    (instr( *symbGetName( fld ), "$" ) = 0) ) then
			if( symbCheckAccess( fld ) ) then
				hListAdd( list, fld )
			elseif( symbHasUserAttribs( fld ) ) then
				errReportEx( FB_ERRMSG_ILLEGALMEMBERACCESS, _
				             symbTypeToStr( FB_DATATYPE_STRUCT, udt ) + "." + *symbGetSourceName( fld ), _
				             forline )
				function = FALSE
			end if
		end if
		fld = symbUdtGetNextField( fld )
	wend
end function

'' Variabila buclei: un CONST local, legat de constanta din ENUM sau de câmp.
private sub hAddLoopVar _
	( _
		byval id as zstring ptr, _
		byval elm as FBSYMBOL ptr, _
		byval index as integer _
	)

	dim as integer dtype = FB_DATATYPE_INTEGER
	dim as FBSYMBOL ptr subtype = NULL
	if( symbIsField( elm ) = FALSE ) then
		dtype = FB_DATATYPE_ENUM
		subtype = symbGetSubtype( elm )
	end if

	'' ca variabila lui FOR EACH, ascunde orice are deja numele acesta
	dim as FBSYMBOL ptr v = symbNewSymbol( FB_SYMBOPT_DOHASH or FB_SYMBOPT_NODUPCHECK, _
	                                       NULL, NULL, NULL, _
	                                       FB_SYMBCLASS_CONST, id, NULL, _
	                                       dtype, subtype, _
	                                       FB_SYMBATTRIB_NONE, FB_PROCATTRIB_NONE )
	v->val.value.s = elm
	v->ofs = index
	v->val.hassuffix = FALSE
	v->stats or= FB_SYMBSTATS_REFLECTVAR
end sub

'' O iterație: corpul, reluat în scope-ul ei.
private sub hStaticForIteration _
	( _
		byval id as zstring ptr, _
		byval elm as FBSYMBOL ptr, _
		byval index as integer, _
		byval owner as FBSYMBOL ptr, _
		byref text as string, _
		byval bodyline as integer, _
		byval forline as integer _
	)

	dim as FB_PARSERSTATE st

	dim as FB_CMPSTMTSTK ptr stk = cCompStmtPush( FB_TK_STATIC )
	stk->stat.isfor = TRUE
	stk->scopenode = astScopeBegin( )

	dim as integer lastisscope = fbGetIsScope( )
	fbSetIsScope( TRUE )

	'' EXIT FOR și CONTINUE FOR nu ies din STATIC FOR, deci nici nu trebuie să pară
	'' că o fac, ieșind din bucla din jur
	dim as FB_CMPSTMTSTK ptr outerfor = parser.stmt.for
	parser.stmt.for = NULL

	hAddLoopVar( id, elm, index )

	dim as integer isfield = symbIsField( elm )
	dim as string desc = *symbGetSourceName( elm ) + "' of '" + _
	                     symbTypeToStr( iif( isfield, FB_DATATYPE_STRUCT, FB_DATATYPE_ENUM ), owner )
	errPushInstLocation( strptr( desc ), @env.inf.name, forline, _
	                     iif( isfield, @"in static for each, field", @"in static for each, value" ) )

	'' ca la antetul unui lambda: sfârșitul textului nu e sfârșitul modulului
	env.includerec += 1
	genReplayBegin( st, text, bodyline, NULL )
	parser.deprecated = st.deprecated

	cProgram( )

	'' un IF fără END IF în corp: genReplayEnd( ) îl închide fără niciun mesaj
	if( (stackGetTOS( @parser.stmt.stk ) <> stk) andalso fbShouldContinue( ) ) then
		cCompStmtCheck( )
	end if

	'' instrucțiunile corpului țin de procedura curentă, deci numărătoarea merge
	'' mai departe: după ea se verifică salturile peste declarații
	dim as integer stmtcnt = parser.stmt.cnt
	genReplayEnd( st )
	parser.stmt.cnt = stmtcnt
	env.includerec -= 1

	errPopInstLocation( )

	parser.stmt.for = outerfor
	fbSetIsScope( lastisscope )

	'' compilare abandonată în mijlocul corpului?
	if( stackGetTOS( @parser.stmt.stk ) <> stk ) then
		exit sub
	end if

	if( stk->scopenode ) then
		astScopeEnd( stk->scopenode )
	end if
	cCompStmtPop( stk )
end sub

'' StaticForStmt  =  STATIC FOR EACH ID IN
''                   (ENUMOF '(' SymbolType ')' | FIELDSOF '(' SymbolType (',' BASE)? ')') EOL
''                   ... NEXT .
private sub cStaticFor( )
	dim as zstring * FB_MAXNAMELEN+1 id
	dim as integer forline = lexLineNum( )
	dim as integer errors = errGetCount( )
	dim as integer dtype = any, isfixlenstr = any
	dim as longint lgt = any
	dim as FBSYMBOL ptr subtype = NULL
	dim as SCANNER sc = any
	dim as integer isfields = FALSE, withbase = FALSE

	dim as integer isallowed = cCompStmtIsAllowed( FB_CMPSTMT_MASK_CODE )

	'' STATIC FOR
	lexSkipToken( LEXCHECK_POST_SUFFIX )
	lexSkipToken( LEXCHECK_POST_SUFFIX )

	'' la orice eroare, corpul se sare odată cu NEXT-ul lui
	do
		if( isallowed = FALSE ) then
			exit do
		end if

		if( hMatchIdOrKw( "EACH", LEXCHECK_POST_SUFFIX ) = FALSE ) then
			errReport( FB_ERRMSG_SYNTAXERROR )
			exit do
		end if

		if( lexGetClass( ) <> FB_TKCLASS_IDENTIFIER ) then
			errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
			exit do
		end if
		lexEatToken( @id, LEXCHECK_NOPERIOD or LEXCHECK_POST_SUFFIX )

		if( hMatchIdOrKw( "IN", LEXCHECK_POST_SUFFIX ) = FALSE ) then
			errReport( FB_ERRMSG_SYNTAXERROR )
			exit do
		end if

		if( hMatchIdOrKw( "ENUMOF", LEXCHECK_POST_SUFFIX ) = FALSE ) then
			if( hMatchIdOrKw( "FIELDSOF", LEXCHECK_POST_SUFFIX ) = FALSE ) then
				errReport( FB_ERRMSG_EXPECTEDENUMOF )
				exit do
			end if
			isfields = TRUE
		end if

		if( hMatch( CHAR_LPRNT ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDLPRNT )
			exit do
		end if

		dim as integer wanted = iif( isfields, FB_DATATYPE_STRUCT, FB_DATATYPE_ENUM )
		dim as integer typeerr = iif( isfields, FB_ERRMSG_EXPECTEDTYPEORUNION, FB_ERRMSG_EXPECTEDENUMTYPE )

		if( cSymbolType( dtype, subtype, lgt, isfixlenstr ) = FALSE ) then
			errReport( typeerr )
			exit do
		end if

		if( typeGetDtAndPtrOnly( dtype ) <> wanted ) then
			errReportEx( typeerr, symbTypeToStr( dtype, subtype ) )
			exit do
		end if

		if( isfields ) then
			'' încă în curs de declarare?
			if( subtype->udt.retdtype = FB_DATATYPE_INVALID ) then
				errReportEx( FB_ERRMSG_INCOMPLETETYPE, symbTypeToStr( dtype, subtype ) )
				exit do
			end if

			if( hMatch( CHAR_COMMA ) ) then
				if( hMatchIdOrKw( "BASE", LEXCHECK_POST_SUFFIX ) = FALSE ) then
					errReport( FB_ERRMSG_SYNTAXERROR )
					exit do
				end if
				withbase = TRUE
			end if
		end if

		if( hMatch( CHAR_RPRNT ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDRPRNT )
			exit do
		end if

		if( hAtEol( ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDEOL )
			exit do
		end if
	loop while( FALSE )

	dim as integer isok = (errGetCount( ) = errors)

	if( hCaptureForBody( sc, isok ) = FALSE ) then
		errReportEx( FB_ERRMSG_EXPECTEDNEXT, NULL, forline )
		genFreeTokens( sc.head )
		'' error recovery: END SUB încheie totuși procedura
		if( lexGetToken( ) = FB_TK_END ) then
			cStatement( )
		end if
		exit sub
	end if

	'' NEXT
	lexSkipToken( LEXCHECK_POST_SUFFIX )
	if( lexGetClass( ) = FB_TKCLASS_IDENTIFIER ) then
		errReport( FB_ERRMSG_FOREACHNEXTVAR )
		hSkipStmt( )
	end if

	if( isok = FALSE ) then
		exit sub
	end if

	dim as integer bodyline = any
	dim as string text = genFlattenTokens( sc.head, bodyline )
	genFreeTokens( sc.head )

	dim as REFLECTLIST list
	if( isfields ) then
		isok = hListFields( list, subtype, withbase, forline )
	else
		hListEnum( list, subtype )
	end if

	if( isok ) then
		errors = errGetCount( )
		fieldloops += iif( isfields, 1, 0 )
		for i as integer = 0 to list.count-1
			hStaticForIteration( @id, list.syms[i], i, subtype, text, bodyline, forline )

			'' aceeași eroare s-ar repeta la fiecare valoare
			if( (errGetCount( ) <> errors) orelse (fbShouldContinue( ) = FALSE) ) then
				exit for
			end if
		next
		fieldloops -= iif( isfields, 1, 0 )
	end if

	deallocate( list.syms )
end sub

'' StaticStmt  =  StaticIfStmt | StaticForStmt .
''
'' De încercat înaintea declarațiilor. STATIC urmat de IF sau FOR era eroare.
function cStaticStmt( ) as integer
	function = FALSE

	if( (lexGetToken( ) <> FB_TK_STATIC) orelse (env.clopt.lang <> FB_LANG_FB) ) then
		exit function
	end if

	select case lexGetLookAhead( 1 )
	case FB_TK_IF
		cStaticIfBegin( )
	case FB_TK_FOR
		cStaticFor( )
	case else
		exit function
	end select

	function = TRUE
end function

'' ---- expresii ----

'' Constanta din ENUM sau câmpul pe care îl reprezintă 'chain_', sau NULL.
private function hLoopVarElm( byval chain_ as FBSYMCHAIN ptr ) as FBSYMBOL ptr
	if( chain_ ) then
		if( symbIsReflectVar( chain_->sym ) ) then
			return chain_->sym->val.value.s
		end if
	end if
	function = NULL
end function

'' Urmează 'f.Type'? Atunci trece de el și întoarce câmpul al cărui tip e, altfel
'' NULL. La intrare tokenul curent e numele lui 'sym'.
function cReflectVarType( byval sym as FBSYMBOL ptr ) as FBSYMBOL ptr
	function = NULL

	if( symbIsReflectVar( sym ) = FALSE ) then
		exit function
	end if

	dim as FBSYMBOL ptr fld = sym->val.value.s
	if( symbIsField( fld ) = FALSE ) then
		exit function
	end if

	if( lexGetLookAhead( 1, LEXCHECK_NOPERIOD ) <> CHAR_DOT ) then
		exit function
	end if
	if( ucase( *lexGetLookAheadText( 2, LEXCHECK_NOPERIOD ) ) <> "TYPE" ) then
		exit function
	end if

	'' ID '.' TYPE
	lexSkipToken( LEXCHECK_NOPERIOD or LEXCHECK_POST_SUFFIX )
	lexSkipToken( LEXCHECK_NOPERIOD )
	lexSkipToken( LEXCHECK_POST_SUFFIX )

	function = fld
end function

private function hBoolConst( byval value as integer ) as ASTNODE ptr
	function = astNewCONSTi( value <> FALSE, FB_DATATYPE_BOOLEAN )
end function

'' f.Name, f.Index ... f.Type( argumente ), după '.'
private function hReflectField( byval sym as FBSYMBOL ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr fld = sym->val.value.s
	dim as string id = ucase( *lexGetText( ) )

	lexSkipToken( LEXCHECK_POST_SUFFIX )

	select case id
	case "NAME"
		function = astNewCONSTstr( symbGetSourceName( fld ) )
	case "INDEX"
		function = astNewCONSTi( sym->ofs )
	case "OFFSET"
		function = astNewCONSTi( symbGetOfs( fld ) )
	case "SIZE"
		function = astNewCONSTi( symbGetSizeOf( fld ) )
	case "ISARRAY"
		function = hBoolConst( symbGetArrayDimensions( fld ) <> 0 )
	case "ISBITFIELD"
		function = hBoolConst( symbFieldIsBitfield( fld ) )
	case "ISCONST"
		function = hBoolConst( typeIsConst( symbGetFullType( fld ) ) )
	case "INUNION"
		function = hBoolConst( symbGetIsUnionField( fld ) orelse _
		                       symbGetUDTIsUnion( symbGetParent( fld ) ) )

	'' un obiect nou, ca 'Tip( argumente )'
	case "TYPE"
		if( symbGetType( fld ) = FB_DATATYPE_STRUCT ) then
			dim as FBSYMBOL ptr udt = symbGetSubtype( fld )
			if( symbGetCompCtorHead( udt ) ) then
				hComplainIfAbstractClass( FB_DATATYPE_STRUCT, udt )
				return cStrIdxOrMemberDeref( cCtorCall( udt ) )
			end if
		end if
		errReport( FB_ERRMSG_SYNTAXERROR )
		function = astNewCONSTi( 0 )

	case else
		errReportEx( FB_ERRMSG_ELEMENTNOTDEFINED, id )
		function = astNewCONSTi( 0 )
	end select
end function

'' v.Name, v.Value
function cReflectVar( byval sym as FBSYMBOL ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr elm = sym->val.value.s
	dim as integer isfield = symbIsField( elm )

	'' ID
	lexSkipToken( LEXCHECK_NOPERIOD or LEXCHECK_POST_SUFFIX )

	'' '.'
	if( lexGetToken( ) <> CHAR_DOT ) then
		errReport( FB_ERRMSG_EXPECTEDPERIOD )
		return iif( isfield, astNewCONSTi( 0 ), astBuildConst( elm ) )
	end if
	lexSkipToken( LEXCHECK_NOPERIOD )

	if( isfield ) then
		return hReflectField( sym )
	end if

	select case ucase( *lexGetText( ) )
	case "NAME"
		lexSkipToken( LEXCHECK_POST_SUFFIX )
		function = astNewCONSTstr( symbGetSourceName( elm ) )

	case "VALUE"
		lexSkipToken( LEXCHECK_POST_SUFFIX )
		function = astBuildConst( elm )

	case else
		errReport( FB_ERRMSG_ELEMENTNOTDEFINED )
		lexSkipToken( LEXCHECK_POST_SUFFIX )
		function = astBuildConst( elm )
	end select
end function

'' '(' (ID | SymbolType) ',' Atribut ')'
''
'' 'sym' e simbolul întrebat, NULL pentru un tip care nu poate avea atribute.
private function hAttribQuery _
	( _
		byref sym as FBSYMBOL ptr, _
		byref id as integer, _
		byref atype as FB_ATTRIBTYPE ptr _
	) as integer

	dim as integer dtype = any, isfixlenstr = any
	dim as longint lgt = any
	dim as FBSYMBOL ptr subtype = any

	function = FALSE

	'' HASATTR|ATTROF '('
	lexSkipToken( LEXCHECK_POST_SUFFIX )
	lexSkipToken( )

	'' 'f', nu 'f.Type'
	sym = hLoopVarElm( lexGetSymChain( ) )
	if( sym ) then
		if( lexGetLookAhead( 1, LEXCHECK_NOPERIOD ) = CHAR_DOT ) then
			sym = NULL
		end if
	end if

	if( sym ) then
		lexSkipToken( LEXCHECK_POST_SUFFIX )
	else
		if( cSymbolType( dtype, subtype, lgt, isfixlenstr ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
			hSkipUntil( CHAR_RPRNT, TRUE )
			exit function
		end if

		select case( typeGetDtAndPtrOnly( dtype ) )
		case FB_DATATYPE_STRUCT, FB_DATATYPE_ENUM
			sym = subtype
		end select
	end if

	if( hMatch( CHAR_COMMA ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDCOMMA )
		hSkipUntil( CHAR_RPRNT, TRUE )
		exit function
	end if

	if( cAttribName( id, atype ) = FALSE ) then
		hSkipUntil( CHAR_RPRNT, TRUE )
		exit function
	end if

	if( hMatch( CHAR_RPRNT ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDRPRNT )
		hSkipUntil( CHAR_RPRNT, TRUE )
	end if

	function = TRUE
end function

'' HASATTR '(' s ',' Atribut ')'
private function cHasAttr( ) as ASTNODE ptr
	dim as FBSYMBOL ptr sym = NULL
	dim as integer id = any, res = FALSE
	dim as FB_ATTRIBTYPE ptr atype = any

	if( hAttribQuery( sym, id, atype ) ) then
		if( sym ) then
			res = (symbFindAttrib( sym, id, atype ) <> NULL)
		end if
	end if

	function = astNewCONSTi( res, FB_DATATYPE_BOOLEAN )
end function

'' ATTROF '(' s ',' Atribut ')' '.' Camp
private function cAttrOf( ) as ASTNODE ptr
	dim as FBSYMBOL ptr sym = NULL
	dim as integer id = any
	dim as FB_ATTRIBTYPE ptr atype = any
	dim as FB_ATTRIB ptr a = NULL

	if( hAttribQuery( sym, id, atype ) = FALSE ) then
		return astNewCONSTi( 0 )
	end if

	'' '.' Camp
	if( hMatch( CHAR_DOT, LEXCHECK_NOPERIOD ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDPERIOD )
		return astNewCONSTi( 0 )
	end if

	'' un atribut al compilatorului nu are câmpuri
	dim as integer index = any
	dim as FB_ATTRIBFIELD ptr fld = NULL
	if( atype ) then
		fld = symbFindAttribField( atype, lexGetText( ), index )
	end if
	if( fld = NULL ) then
		errReport( FB_ERRMSG_ELEMENTNOTDEFINED )
		lexSkipToken( LEXCHECK_POST_SUFFIX )
		return astNewCONSTi( 0 )
	end if
	lexSkipToken( LEXCHECK_POST_SUFFIX )

	if( sym ) then
		a = symbFindAttrib( sym, id, atype )
	end if
	if( a = NULL ) then
		errReportEx( FB_ERRMSG_ATTRIBUTENOTSET, symbGetName( atype->sym ) )
		return astNewCONSTz( fld->dtype, fld->subtype )
	end if

	select case( typeGetDtOnly( fld->dtype ) )
	case FB_DATATYPE_STRING, FB_DATATYPE_USTRING
		'' literalul, ca și cum ar fi scris aici; conversia o face cine îl folosește
		function = astNewVAR( a->args[index].s )

	case else
		function = astNewCONST( @a->args[index], fld->dtype, fld->subtype )
	end select
end function

'' Același tip? Un tip pointer la procedură are câte un prototip pentru fiecare
'' scope în care e scris, deci se compară după semnătură.
private function hIsSameType _
	( _
		byval dtype1 as integer, byval subtype1 as FBSYMBOL ptr, byval lgt1 as longint, _
		byval dtype2 as integer, byval subtype2 as FBSYMBOL ptr, byval lgt2 as longint _
	) as integer

	if( dtype1 <> dtype2 ) then
		return FALSE
	end if

	select case( typeGetDtOnly( dtype1 ) )
	case FB_DATATYPE_FUNCTION
		if( subtype1 = subtype2 ) then
			return TRUE
		end if

		dim as string id1, id2
		symbMangleType( id1, dtype1, subtype1, FB_MANGLEOPT_KEEPTOPCONST )
		symbMangleResetAbbrev( )
		symbMangleType( id2, dtype2, subtype2, FB_MANGLEOPT_KEEPTOPCONST )
		symbMangleResetAbbrev( )
		function = (id1 = id2)

	'' STRING * 8 și STRING * 9
	case FB_DATATYPE_FIXSTR, FB_DATATYPE_FIXUSTR, FB_DATATYPE_CHAR, FB_DATATYPE_WCHAR
		function = (lgt1 = lgt2)

	case else
		function = (subtype1 = subtype2)
	end select
end function

'' ISSAME '(' SymbolType ',' SymbolType ')'
private function cIsSame( ) as ASTNODE ptr
	dim as integer dtype(0 to 1) = any, isfixlenstr = any
	dim as longint lgt(0 to 1) = any
	dim as FBSYMBOL ptr subtype(0 to 1) = any

	'' ISSAME '('
	lexSkipToken( LEXCHECK_POST_SUFFIX )
	lexSkipToken( )

	for i as integer = 0 to 1
		if( cSymbolType( dtype(i), subtype(i), lgt(i), isfixlenstr ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
			hSkipUntil( CHAR_RPRNT, TRUE )
			return astNewCONSTi( FALSE, FB_DATATYPE_BOOLEAN )
		end if

		if( i = 0 ) then
			if( hMatch( CHAR_COMMA ) = FALSE ) then
				errReport( FB_ERRMSG_EXPECTEDCOMMA )
				hSkipUntil( CHAR_RPRNT, TRUE )
				return astNewCONSTi( FALSE, FB_DATATYPE_BOOLEAN )
			end if
		end if
	next

	if( hMatch( CHAR_RPRNT ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDRPRNT )
		hSkipUntil( CHAR_RPRNT, TRUE )
	end if

	function = astNewCONSTi( hIsSameType( dtype(0), subtype(0), lgt(0), _
	                                      dtype(1), subtype(1), lgt(1) ), _
	                         FB_DATATYPE_BOOLEAN )
end function

'' Începe aici un FIELDOF( )?  De întrebat doar unde ar putea fi și un nume nou:
'' 'redim fieldof( 1 to 3 ) as long' declară un tablou. Contează doar unde există o
'' variabilă de buclă, adică în buclă sau într-un lambda scris în ea.
function cIsFieldOf( ) as integer
	function = FALSE

	if( (env.clopt.lang <> FB_LANG_FB) orelse (lexGetClass( ) <> FB_TKCLASS_IDENTIFIER) ) then
		exit function
	end if
	if( (lexGetSymChain( ) <> NULL) orelse (ucase( *lexGetText( ) ) <> "FIELDOF") ) then
		exit function
	end if
	if( lexGetLookAhead( 1 ) <> CHAR_LPRNT ) then
		exit function
	end if

	if( fieldloops > 0 ) then
		return TRUE
	end if

	if( symb.sitetypes ) then
		dim as FB_SITETYPE ptr n = symb.sitetypes->head
		while( n )
			if( symbIsReflectVar( n->sym ) ) then
				if( symbIsField( n->sym->val.value.s ) ) then
					return TRUE
				end if
			end if
			n = n->next
		wend
	end if
end function

'' FIELDOF '(' Expression ',' f ')' și ce poate urma după un câmp
''
'' La fel ca 'x.camp': se citește, se scrie, are adresă, se indexează.
private function cFieldOf( ) as ASTNODE ptr
	'' ca într-o paranteză (cParentExpression), indiferent unde e scris
	dim as integer eqinparens = fbGetEqInParensOnly( )
	dim as integer gtinparens = fbGetGtInParensOnly( )
	dim as integer idxinparens = fbGetIdxInParensOnly( )
	dim as integer isexpr = fbGetIsExpression( )
	dim as integer checkarray = fbGetCheckArray( )
	dim as integer prntopt = fbGetPrntOptional( )
	fbSetEqInParensOnly( FALSE )
	fbSetGtInParensOnly( FALSE )
	fbSetIdxInParensOnly( FALSE )
	fbSetIsExpression( TRUE )
	fbSetCheckArray( TRUE )
	fbSetPrntOptional( FALSE )

	'' FIELDOF '('
	lexSkipToken( LEXCHECK_POST_SUFFIX )
	lexSkipToken( )

	dim as ASTNODE ptr expr = cExpression( )

	fbSetEqInParensOnly( eqinparens )
	fbSetGtInParensOnly( gtinparens )
	fbSetIdxInParensOnly( idxinparens )
	fbSetIsExpression( isexpr )
	fbSetCheckArray( checkarray )
	fbSetPrntOptional( prntopt )

	dim as FBSYMBOL ptr fld = NULL
	do
		if( expr = NULL ) then
			errReport( FB_ERRMSG_EXPECTEDEXPRESSION )
			exit do
		end if

		if( hMatch( CHAR_COMMA ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDCOMMA )
			exit do
		end if

		fld = hLoopVarElm( lexGetSymChain( ) )
		if( fld ) then
			if( symbIsField( fld ) = FALSE ) then
				fld = NULL
			end if
		end if
		if( fld = NULL ) then
			errReport( FB_ERRMSG_EXPECTEDFIELDVAR )
			exit do
		end if
		lexSkipToken( LEXCHECK_POST_SUFFIX )

		if( hMatch( CHAR_RPRNT ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDRPRNT )
			fld = NULL
			exit do
		end if

		'' câmpul e al tipului lui x sau al unei baze a lui?
		dim as FBSYMBOL ptr owner = symbGetParent( fld )
		while( symbGetUDTIsAnon( owner ) )
			owner = symbGetUDTAnonParent( owner )
		wend

		dim as FBSYMBOL ptr udt = NULL
		if( (typeGetDtAndPtrOnly( astGetFullType( expr ) ) = FB_DATATYPE_STRUCT) andalso _
		    (astIsNIDXARRAY( expr ) = FALSE) ) then
			udt = astGetSubtype( expr )
		end if
		if( udt <> owner ) then
			if( symbGetUDTBaseLevel( udt, owner ) = 0 ) then
				errReportEx( FB_ERRMSG_TYPEMISMATCH, _
				             "FIELDOF( ), expected " + symbTypeToStr( FB_DATATYPE_STRUCT, owner ) )
				astDelTree( expr )
				return astNewCONSTi( 0 )
			end if
		end if

		return cKnownField( expr, fld, checkarray )
	loop while( FALSE )

	'' error recovery
	hSkipUntil( CHAR_RPRNT, TRUE )
	astDelTree( expr )
	function = astNewCONSTi( 0 )
end function

'' Un nume fără niciun simbol vizibil: e una din cele patru?  NULL dacă nu.
function cReflectFunction( ) as ASTNODE ptr
	function = NULL

	if( (env.clopt.lang <> FB_LANG_FB) orelse fbGetIsPP( ) ) then
		exit function
	end if

	if( lexGetClass( ) <> FB_TKCLASS_IDENTIFIER ) then
		exit function
	end if

	dim as string id = ucase( *lexGetText( ) )
	select case id
	case "HASATTR", "ATTROF", "ISSAME", "FIELDOF"
	case else
		exit function
	end select

	if( lexGetLookAhead( 1 ) <> CHAR_LPRNT ) then
		exit function
	end if

	select case id
	case "HASATTR" : function = cHasAttr( )
	case "ATTROF"  : function = cAttrOf( )
	case "ISSAME"  : function = cIsSame( )
	case "FIELDOF" : function = cFieldOf( )
	end select
end function
