'' atribute: '[' Nume ('(' argumente ')')? (',' ...)* ']' înaintea unei declarații
''
'' '[' nu putea începe o instrucțiune, un câmp sau o constantă de ENUM, deci
'' poziția e liberă. Numele atributelor nu sunt cuvinte cheie: se compară după
'' text, doar între paranteze, ca 'deprecated' și 'must_use' să rămână bune ca
'' nume de variabile.
''
'' Atributele citite se dau ca parametru declarației care urmează, nu printr-o
'' variabilă globală: un antet poate instanția un generic, iar corpul acestuia
'' trece prin aceleași funcții.
''
'' chng: dec/2026 written

#include once "fb.bi"
#include once "fbint.bi"
#include once "parser.bi"
#include once "ast.bi"

type ATTRIBDEF
	name        as const zstring ptr
	targets     as FB_ATTRIBTARGET              '' pe ce poate sta
end type

'' în ordinea din FB_ATTRIBID
dim shared attribdefs( 0 to FB_ATTRIBIDS-1 ) as const ATTRIBDEF => _
{ _
	/'FB_ATTRIBID_MUSTUSE   '/ ( @"MUST_USE"  , FB_ATTRIBTARGET_TYPE or FB_ATTRIBTARGET_FUNCTION ), _
	/'FB_ATTRIBID_DEPRECATED'/ ( @"DEPRECATED", FB_ATTRIBTARGET_ALL ) _
}

'' Începe aici o listă de atribute? Doar în -lang fb.
function cIsAttribList( ) as integer
	if( env.clopt.lang <> FB_LANG_FB ) then
		return FALSE
	end if
	function = (lexGetToken( ) = CHAR_LBRACKET)
end function

'' '(' "mesaj" ')'
''
'' Un string constant, nu neapărat un literal: poate veni și dintr-un CONST.
private function hTextArg( ) as zstring ptr
	function = NULL

	'' '('
	lexSkipToken( )

	dim as ASTNODE ptr expr = cExpression( )
	dim as FBSYMBOL ptr litsym = NULL
	if( expr ) then
		litsym = astGetStrLitSymbol( expr )
	end if

	if( litsym = NULL ) then
		errReportEx( FB_ERRMSG_EXPECTEDCONST, attribdefs(FB_ATTRIBID_DEPRECATED).name, , , " string" )
	else
		dim as string text
		if( symbGetType( litsym ) = FB_DATATYPE_WCHAR ) then
			text = str( *hUnescapeW( symbGetVarLitTextW( litsym ) ) )
		else
			text = *hUnescape( symbGetVarLitText( litsym ) )
		end if

		dim as zstring ptr res = ZstrAllocate( len( text ) )
		*res = text
		function = res
	end if

	if( expr ) then
		astDelTree( expr )
	end if

	'' ')'
	if( hMatch( CHAR_RPRNT ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDRPRNT )
		'' cAttribList( ) continuă de la ']'
		hSkipUntil( CHAR_RBRACKET )
	end if
end function

private function hAttribText( byval a as FB_ATTRIB ptr ) as const zstring ptr
	if( a->atype ) then
		function = symbGetName( a->atype->sym )
	else
		function = attribdefs(a->id).name
	end if
end function

private function hAttribTargets( byval a as FB_ATTRIB ptr ) as FB_ATTRIBTARGET
	if( a->atype ) then
		'' doar ce se poate parcurge cu STATIC FOR EACH sau numi în HASATTR( )
		function = FB_ATTRIBTARGET_ENUM or FB_ATTRIBTARGET_ENUMCONST or _
		           FB_ATTRIBTARGET_TYPE or FB_ATTRIBTARGET_FIELD
	else
		function = attribdefs(a->id).targets
	end if
end function

'' Numele unui atribut: unul din attribdefs() sau unul declarat în program, căutat
'' ca orice tip, deci și 'Biblioteca.Nume'. FALSE, cu eroare, dacă nu există.
function cAttribName( byref id as integer, byref atype as FB_ATTRIBTYPE ptr ) as integer
	id = INVALID
	atype = NULL
	function = FALSE

	select case( lexGetClass( ) )
	case FB_TKCLASS_IDENTIFIER, FB_TKCLASS_KEYWORD, FB_TKCLASS_QUIRKWD
	case else
		errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
		exit function
	end select

	if( lexGetLookAhead( 1, LEXCHECK_NOPERIOD ) <> CHAR_DOT ) then
		dim as string ucid = ucase( *lexGetText( ) )
		for i as integer = 0 to FB_ATTRIBIDS-1
			if( ucid = *attribdefs(i).name ) then
				id = i
				lexSkipToken( LEXCHECK_POST_SUFFIX )
				return TRUE
			end if
		next
	end if

	dim as FBSYMBOL ptr base_parent = any
	dim as FBSYMCHAIN ptr chain_ = cIdentifier( base_parent, FB_IDOPT_DEFAULT )
	while( chain_ )
		dim as FBSYMBOL ptr sym = chain_->sym
		while( sym )
			if( symbGetClass( sym ) = FB_SYMBCLASS_TYPEDEF ) then
				atype = symbFindAttribType( sym )
				if( atype ) then
					symbCheckDeprecated( sym )
					id = FB_ATTRIBID_USER
					lexSkipToken( LEXCHECK_POST_SUFFIX )
					return TRUE
				end if
			end if
			sym = sym->hash.next
		wend
		chain_ = symbChainGetNext( chain_ )
	wend

	'' Eroare, nu avertisment: un nume scris greșit s-ar pierde în tăcere
	errReportEx( FB_ERRMSG_UNKNOWNATTRIBUTE, *lexGetText( ) )
end function

'' O constantă de tipul câmpului 'fld'.
private function hFieldValue( byval fld as FB_ATTRIBFIELD ptr, byref value as FBVALUE ) as integer
	function = FALSE
	value.i = 0

	dim as ASTNODE ptr expr = cExpression( )
	if( expr = NULL ) then
		errReport( FB_ERRMSG_EXPECTEDEXPRESSION )
		exit function
	end if

	select case( typeGetDtOnly( fld->dtype ) )
	case FB_DATATYPE_STRING, FB_DATATYPE_USTRING
		value.s = astGetStrLitSymbol( expr )
		astDelTree( expr )
		if( value.s = NULL ) then
			errReportEx( FB_ERRMSG_EXPECTEDCONST, fld->name, , , " string" )
			exit function
		end if
		return TRUE
	end select

	if( astIsCONST( expr ) = FALSE ) then
		errReportEx( FB_ERRMSG_EXPECTEDCONST, fld->name )
		astDelTree( expr )
		exit function
	end if

	if( astCheckASSIGNToType( fld->dtype, fld->subtype, expr, FALSE ) = FALSE ) then
		errReportEx( FB_ERRMSG_TYPEMISMATCH, fld->name )
		astDelTree( expr )
		exit function
	end if

	expr = astNewCONV( fld->dtype, fld->subtype, expr )
	if( expr = NULL ) then
		errReportEx( FB_ERRMSG_INVALIDDATATYPES, fld->name )
		exit function
	end if

	value = *astConstGetVal( expr )
	astDelTree( expr )
	function = TRUE
end function

'' '(' (Expression | Camp '=' Expression) (',' ...)* ')'
''
'' Întâi cele pe poziție, apoi cele cu nume; restul iau valoarea din declarația
'' atributului.
private function hUserArgs( byval a as FB_ATTRIB ptr ) as integer
	dim as FB_ATTRIBTYPE ptr atype = a->atype
	dim as FB_ATTRIBFIELD ptr fld = any
	dim as integer index = 0, isnamed = FALSE

	function = FALSE

	'' bit i: câmpul i are valoare
	if( atype->fields = 0 ) then
		return TRUE
	end if
	a->args = xcallocate( sizeof( FBVALUE ) * atype->fields )
	dim as byte ptr isset = xcallocate( atype->fields )
	dim as integer isok = TRUE

	if( hMatch( CHAR_LPRNT ) ) then
		if( lexGetToken( ) <> CHAR_RPRNT ) then
			fld = atype->fieldhead
			do
				'' Camp '='?
				dim as integer hasname = FALSE
				select case( lexGetClass( ) )
				case FB_TKCLASS_IDENTIFIER, FB_TKCLASS_KEYWORD, FB_TKCLASS_QUIRKWD
					hasname = hIsAssignToken( lexGetLookAhead( 1 ) )
				end select

				if( hasname ) then
					isnamed = TRUE
					fld = symbFindAttribField( atype, lexGetText( ), index )
					if( fld = NULL ) then
						errReport( FB_ERRMSG_ELEMENTNOTDEFINED )
						isok = FALSE
						exit do
					end if
					if( isset[index] ) then
						errReportEx( FB_ERRMSG_DUPDEFINITION, fld->name )
						isok = FALSE
						exit do
					end if
					lexSkipToken( LEXCHECK_POST_SUFFIX )
					lexSkipToken( )
				elseif( isnamed ) then
					errReport( FB_ERRMSG_SYNTAXERROR )
					isok = FALSE
					exit do
				elseif( fld = NULL ) then
					errReportEx( FB_ERRMSG_ARGCNTMISMATCH, symbGetName( atype->sym ) )
					isok = FALSE
					exit do
				end if

				if( hFieldValue( fld, a->args[index] ) = FALSE ) then
					isok = FALSE
					exit do
				end if
				isset[index] = TRUE

				if( isnamed = FALSE ) then
					fld = fld->next
					index += 1
				end if
			loop while( hMatch( CHAR_COMMA ) )
		end if

		if( isok ) then
			if( hMatch( CHAR_RPRNT ) = FALSE ) then
				errReport( FB_ERRMSG_EXPECTEDRPRNT )
				isok = FALSE
			end if
		end if
	end if

	if( isok ) then
		fld = atype->fieldhead
		index = 0
		while( fld )
			if( isset[index] = FALSE ) then
				if( fld->hasdefault = FALSE ) then
					errReportEx( FB_ERRMSG_ARGCNTMISMATCH, *symbGetName( atype->sym ) + "." + *fld->name )
					exit while
				end if
				a->args[index] = fld->defvalue
			end if
			fld = fld->next
			index += 1
		wend
	else
		'' error recovery: cAttribList( ) continuă de la ']'
		hSkipUntil( CHAR_RBRACKET )
	end if

	'' după o eroare, un string rămâne gol, nu NULL
	fld = atype->fieldhead
	index = 0
	while( fld )
		select case( fld->dtype )
		case FB_DATATYPE_STRING, FB_DATATYPE_USTRING
			if( a->args[index].s = NULL ) then
				a->args[index].s = symbAllocStrConst( "", 0 )
			end if
		end select
		fld = fld->next
		index += 1
	wend

	deallocate( isset )
	function = isok
end function

'' Nume ('(' argumente ')')?
private function hAttrib( ) as FB_ATTRIB ptr
	dim as integer linenum = lexLineNum( ), id = any
	dim as FB_ATTRIBTYPE ptr atype = any

	if( cAttribName( id, atype ) = FALSE ) then
		return NULL
	end if

	dim as FB_ATTRIB ptr a = symbNewAttrib( id, linenum )

	select case( id )
	case FB_ATTRIBID_USER
		a->atype = atype
		if( atype->fields = 0 ) then
			'' 'Ascuns' sau 'Ascuns( )'
			if( hMatch( CHAR_LPRNT ) ) then
				if( hMatch( CHAR_RPRNT ) = FALSE ) then
					errReportEx( FB_ERRMSG_ARGCNTMISMATCH, symbGetName( atype->sym ) )
					hSkipUntil( CHAR_RBRACKET )
				end if
			end if
		else
			hUserArgs( a )
		end if

	case FB_ATTRIBID_DEPRECATED
		if( lexGetToken( ) = CHAR_LPRNT ) then
			a->text = hTextArg( )
		end if
	end select

	function = a
end function

'' Câmp: DIM? ('Nume as Tip (= valoare)?' | 'as Tip Nume (= valoare)? (, ...)*')
private sub hAttribFieldDecl( byval atype as FB_ATTRIBTYPE ptr )
	dim as integer dtype = any, isfixlenstr = any
	dim as longint lgt = any
	dim as FBSYMBOL ptr subtype = any
	dim as zstring * FB_MAXNAMELEN+1 id

	'' ca la câmpurile unui TYPE
	hMatch( FB_TK_DIM, LEXCHECK_POST_SUFFIX )

	dim as integer ismulti = hMatch( FB_TK_AS, LEXCHECK_POST_SUFFIX )

	do
		if( ismulti ) then
			if( cSymbolType( dtype, subtype, lgt, isfixlenstr ) = FALSE ) then
				errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
				exit do
			end if
			ismulti = 2
		end if

		do
			select case( lexGetClass( ) )
			case FB_TKCLASS_IDENTIFIER, FB_TKCLASS_KEYWORD, FB_TKCLASS_QUIRKWD
			case else
				errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
				exit do, do
			end select
			lexEatToken( @id, LEXCHECK_POST_SUFFIX )

			if( ismulti = FALSE ) then
				if( hMatch( FB_TK_AS, LEXCHECK_POST_SUFFIX ) = FALSE ) then
					errReport( FB_ERRMSG_SYNTAXERROR )
					exit do, do
				end if
				if( cSymbolType( dtype, subtype, lgt, isfixlenstr ) = FALSE ) then
					errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
					exit do, do
				end if
			end if

			'' doar ce se poate scrie ca o constantă
			select case( typeGetDtAndPtrOnly( dtype ) )
			case FB_DATATYPE_BOOLEAN, FB_DATATYPE_BYTE, FB_DATATYPE_UBYTE, _
			     FB_DATATYPE_SHORT, FB_DATATYPE_USHORT, FB_DATATYPE_LONG, FB_DATATYPE_ULONG, _
			     FB_DATATYPE_INTEGER, FB_DATATYPE_UINT, FB_DATATYPE_LONGINT, FB_DATATYPE_ULONGINT, _
			     FB_DATATYPE_ENUM, FB_DATATYPE_SINGLE, FB_DATATYPE_DOUBLE, _
			     FB_DATATYPE_STRING, FB_DATATYPE_USTRING
			case else
				errReportEx( FB_ERRMSG_INVALIDDATATYPES, id )
				dtype = FB_DATATYPE_INTEGER
				subtype = NULL
			end select

			dim as FB_ATTRIBFIELD ptr fld = symbAddAttribField( atype, @id, typeGetDtAndPtrOnly( dtype ), subtype )
			if( fld = NULL ) then
				errReportEx( FB_ERRMSG_DUPDEFINITION, id )
				exit do, do
			end if

			if( cAssignToken( ) ) then
				fld->hasdefault = TRUE
				if( hFieldValue( fld, fld->defvalue ) = FALSE ) then
					exit do, do
				end if
			end if
		loop while( ismulti andalso hMatch( CHAR_COMMA ) )
		exit sub
	loop while( FALSE )

	'' error recovery
	hSkipStmt( )
end sub

'' AttribTypeDecl  =  TYPE ID ATTRIBUTE EOL Camp* END TYPE .
''
'' La intrare, tokenul curent e cel de după ATTRIBUTE. Nu e un tip de date: nu se
'' declară variabile de tipul lui și nu ajunge în program.
sub cAttribTypeDecl _
	( _
		byval attrib as FB_SYMBATTRIB, _
		byval id as zstring ptr, _
		byval attribs as FB_ATTRIB ptr _
	)

	'' Atributele se leagă de simboluri care trăiesc până la sfârșitul modulului
	if( parser.scope > FB_MAINSCOPE ) then
		errReportEx( FB_ERRMSG_ILLEGALINSIDEASCOPE, id )
	end if

	dim as FBSYMBOL ptr sym = symbAddTypedef( id, FB_DATATYPE_VOID, NULL, 0 )
	if( sym = NULL ) then
		errReportEx( FB_ERRMSG_DUPDEFINITION, id )
	else
		sym->attrib or= attrib and (FB_SYMBATTRIB_VIS_PRIVATE or FB_SYMBATTRIB_VIS_PROTECTED)
		cApplyAttribs( sym, attribs, FB_ATTRIBTARGET_TYPEDEF )
	end if

	dim as FB_ATTRIBTYPE ptr atype = symbNewAttribType( sym )

	cComment( )
	hEmitCurrLine( )
	if( cStmtSeparator( ) = FALSE ) then
		errReport( FB_ERRMSG_EXPECTEDEOL )
		hSkipUntil( INVALID, TRUE )
	end if

	do
		while( (cComment( ) or cStmtSeparator( )) and (lexGetToken( ) <> FB_TK_EOF) )
		wend

		select case( lexGetToken( ) )
		case FB_TK_EOF, FB_TK_END
			exit do
		end select

		hAttribFieldDecl( atype )

		cComment( )
		hEmitCurrLine( )
		if( cStmtSeparator( ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDEOL )
			hSkipUntil( INVALID, TRUE )
		end if
	loop

	'' END TYPE
	if( hMatch( FB_TK_END, LEXCHECK_POST_SUFFIX ) ) then
		if( hMatch( FB_TK_TYPE, LEXCHECK_POST_SUFFIX ) ) then
			exit sub
		end if
	end if
	errReport( FB_ERRMSG_EXPECTEDENDTYPE )
	hSkipStmt( )
end sub

'' După un ']' care lipsește: urmează declarația?
private function hAtDeclStart( ) as integer
	dim as integer nexttk = lexGetLookAhead( 1 )

	if( lexGetToken( ) = FB_TK_EOL ) then
		return TRUE
	end if

	select case lexGetClass( )
	case FB_TKCLASS_KEYWORD, FB_TKCLASS_QUIRKWD
		function = (nexttk <> CHAR_RBRACKET)

	case FB_TKCLASS_IDENTIFIER
		'' un câmp sau o valoare de ENUM
		select case nexttk
		case FB_TK_AS, FB_TK_ASSIGN, CHAR_COMMA, FB_TK_EOL, FB_TK_EOF, _
		     FB_TK_STMTSEP, FB_TK_COMMENT, FB_TK_REM
			function = TRUE
		end select
	end select
end function

'' ('[' Attrib (',' Attrib)* ']' EOL*)+
''
'' La intrare tokenul curent e '['. La ieșire e primul token al declarației, care
'' poate fi pe același rând sau pe unul de mai jos.
function cAttribList( ) as FB_ATTRIB ptr
	dim as FB_ATTRIB ptr head = NULL, tail = NULL

	do
		'' '['
		lexSkipToken( )

		do
			dim as FB_ATTRIB ptr a = hAttrib( )

			if( a = NULL ) then
				'' error recovery: sari peste acest atribut
				hSkipUntil( CHAR_RBRACKET )
				exit do
			end if

			if( symbFindAttribInList( head, a->id, a->atype ) ) then
				errReportEx( FB_ERRMSG_DUPDEFINITION, hAttribText( a ) )
			elseif( tail ) then
				tail->next = a
				tail = a
			else
				head = a
				tail = a
			end if
		loop while( hMatch( CHAR_COMMA ) )

		'' ']'
		if( hMatch( CHAR_RBRACKET ) = FALSE ) then
			errReport( FB_ERRMSG_EXPECTEDRBRACKET )
			'' error recovery: '[must_use function F( )' continuă cu declarația,
			'' '[must_use 5] function F( )' sare peste ce e în plus
			if( hAtDeclStart( ) = FALSE ) then
				hSkipUntil( CHAR_RBRACKET, TRUE )
			end if
		end if

		'' declarația poate începe pe alt rând
		do
			cComment( )
			if( lexGetToken( ) <> FB_TK_EOL ) then
				exit do
			end if
			hEmitCurrLine( )
			parser.stmt.cnt += 1
			lexSkipToken( )
		loop
	loop while( lexGetToken( ) = CHAR_LBRACKET )

	function = head
end function

'' După atribute nu a venit ceva ce le poate purta.
sub cDisallowAttribs( byval attribs as FB_ATTRIB ptr )
	while( attribs )
		errReportEx( FB_ERRMSG_ATTRIBUTENOTALLOWED, hAttribText( attribs ), attribs->linenum )
		attribs = attribs->next
	wend
end sub

'' Leagă atributele de simbolul declarat.
sub cApplyAttribs _
	( _
		byval sym as FBSYMBOL ptr, _
		byval attribs as FB_ATTRIB ptr, _
		byval target as FB_ATTRIBTARGET _
	)

	while( attribs )
		if( (hAttribTargets( attribs ) and target) = 0 ) then
			errReportEx( FB_ERRMSG_ATTRIBUTENOTALLOWED, hAttribText( attribs ), attribs->linenum )
		elseif( sym ) then
			symbAddAttrib( sym, attribs )

			'' același bit ca la 'type X must_use'
			if( (attribs->id = FB_ATTRIBID_MUSTUSE) andalso symbIsStruct( sym ) ) then
				symbSetUDTIsMustUse( sym )
			end if
		end if

		attribs = attribs->next
	wend
end sub

'' La fel, pentru o procedură; 'tk' e cuvântul cu care începe.
sub cApplyProcAttribs _
	( _
		byval proc as FBSYMBOL ptr, _
		byval attribs as FB_ATTRIB ptr, _
		byval tk as integer _
	)

	select case( tk )
	case FB_TK_FUNCTION
		cApplyAttribs( proc, attribs, FB_ATTRIBTARGET_FUNCTION )
	case FB_TK_SUB
		cApplyAttribs( proc, attribs, FB_ATTRIBTARGET_SUB )
	case else
		cDisallowAttribs( attribs )
	end select
end sub

'' Cât se parsează o declarație [deprecated], folosirea altor simboluri
'' [deprecated] nu se semnalează (vezi symbInsideDeprecated).
sub cEnterAttribDecl( byval attribs as FB_ATTRIB ptr )
	if( symbFindAttribInList( attribs, FB_ATTRIBID_DEPRECATED ) ) then
		parser.deprecated += 1
	end if
end sub

sub cLeaveAttribDecl( byval attribs as FB_ATTRIB ptr )
	if( symbFindAttribInList( attribs, FB_ATTRIBID_DEPRECATED ) ) then
		parser.deprecated -= 1
	end if
end sub
