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

'' Nume ('(' argumente ')')?
private function hAttrib( ) as FB_ATTRIB ptr
	function = NULL

	select case( lexGetClass( ) )
	case FB_TKCLASS_IDENTIFIER, FB_TKCLASS_KEYWORD, FB_TKCLASS_QUIRKWD
	case else
		errReport( FB_ERRMSG_EXPECTEDIDENTIFIER )
		exit function
	end select

	dim as string id = *lexGetText( )
	dim as string ucid = ucase( id )
	dim as integer linenum = lexLineNum( )
	dim as FB_ATTRIB ptr a = NULL

	for i as integer = 0 to FB_ATTRIBIDS-1
		if( ucid = *attribdefs(i).name ) then
			a = symbNewAttrib( i, linenum )
			exit for
		end if
	next

	'' Eroare, nu avertisment: un nume scris greșit s-ar pierde în tăcere
	if( a = NULL ) then
		errReportEx( FB_ERRMSG_UNKNOWNATTRIBUTE, id )
		exit function
	end if

	lexSkipToken( LEXCHECK_POST_SUFFIX )

	if( (a->id = FB_ATTRIBID_DEPRECATED) andalso (lexGetToken( ) = CHAR_LPRNT) ) then
		a->text = hTextArg( )
	end if

	function = a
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

			if( symbFindAttribInList( head, a->id ) ) then
				errReportEx( FB_ERRMSG_DUPDEFINITION, attribdefs(a->id).name )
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
			hSkipUntil( CHAR_RBRACKET, TRUE )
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
		errReportEx( FB_ERRMSG_ATTRIBUTENOTALLOWED, attribdefs(attribs->id).name, attribs->linenum )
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
		if( (attribdefs(attribs->id).targets and target) = 0 ) then
			errReportEx( FB_ERRMSG_ATTRIBUTENOTALLOWED, attribdefs(attribs->id).name, attribs->linenum )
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
