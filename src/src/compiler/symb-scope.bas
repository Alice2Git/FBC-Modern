'' symbol table module for scopes
''
'' chng: sep/2004 written [v1ctor]


#include once "fb.bi"
#include once "fbint.bi"
#include once "parser.bi"
#include once "list.bi"
#include once "ast.bi"
#include once "rtl.bi"

'':::::
function symbAddScope _
	( _
		byval backnode as ASTNODE ptr _
	) as FBSYMBOL ptr

	dim as FBSYMBOL ptr s

	s = symbNewSymbol( FB_SYMBOPT_NONE, _
	                   NULL, _
	                   symb.symtb, NULL, _
	                   FB_SYMBCLASS_SCOPE, _
	                   NULL, NULL, _
	                   FB_DATATYPE_INVALID, NULL, FB_SYMBATTRIB_NONE, FB_PROCATTRIB_NONE )

	symbSymbTbInit( s->scp.symtb, s )
	s->scp.backnode = backnode

	function = s

end function

'':::::
sub symbDelScope _
	( _
		byval scp as FBSYMBOL ptr _
	)

	if( scp = NULL ) then
		exit sub
	end if

	'' del all symbols inside the scope block
	do
		'' starting from last because of the USING's that could be
		'' referencing a namespace in the same scope block
		dim as FBSYMBOL ptr s = scp->scp.symtb.tail
		if( s = NULL ) then
			exit do
		end if

		symbDelSymbol( s, TRUE )
	loop

	'' del the scope node
	symbFreeSymbol( scp )

end sub

'' Mută tipurile declarate într-o procedură din tabela ei (și din scope-urile
'' imbricate) în tabela globală, înainte ca simbolurile locale să fie șterse.
''
'' Un tip local folosit ca argument de tip -- 'M( of L )( q )', 'Box( of L )' --
'' trăiește mai mult decât procedura lui: corpul procedurii generice și metodele
'' tipului generic se compilează la următoarea instrucțiune de la nivel de modul,
'' iar instanțierea rămâne în cache.  Până atunci L era deja șters, iar
'' compilatorul citea memorie eliberată: segfault, sau nume fără sens în codul C.
''
'' Se mută toate tipurile, nu doar cele folosite ca argumente, fiindcă un argument
'' le poate folosi pe celelalte prin câmpuri și prin parametrii unui pointer la
'' procedură.  Numele nu mai e vizibil, simbolul iese din hash ca la ștergere.
''
'' De la coadă și mereu la începutul tabelei globale: se păstrează ordinea dintre
'' ele, iar symbDelGlobalTb(), care șterge de la coadă, ajunge la ele după tot ce
'' le folosește.
sub symbKeepLocalTypes _
	( _
		byval tb as FBSYMBOLTB ptr _
	)

	dim as FBSYMBOL ptr s = tb->tail
	while( s <> NULL )
		dim as FBSYMBOL ptr prv = s->prev
		dim as integer keep = FALSE

		select case as const( symbGetClass( s ) )
		case FB_SYMBCLASS_SCOPE
			symbKeepLocalTypes( @s->scp.symtb )
		case FB_SYMBCLASS_STRUCT, FB_SYMBCLASS_ENUM, FB_SYMBCLASS_FWDREF
			keep = TRUE
		case FB_SYMBCLASS_PROC
			'' prototipul unui tip pointer la procedură
			keep = symbGetIsFuncPtr( s )
		end select

		if( keep ) then
			dim as FBSYMBOLTB ptr glob = @symbGetGlobalTb( )

			symbDelFromHash( s )
			symbFreeSymbol_UnlinkOnly( s )

			s->symtb = glob
			s->next = glob->head
			if( glob->head <> NULL ) then
				glob->head->prev = s
			else
				glob->tail = s
			end if
			glob->head = s
		end if

		s = prv
	wend

end sub

'':::::
sub symbDelScopeTb _
	( _
		byval scp as FBSYMBOL ptr _
	)

	'' for each symbol declared inside the SCOPE block..
	dim as FBSYMBOL ptr s = scp->scp.symtb.tail
	do while( s <> NULL )
		'' remove from hash only

		'' not a namespace import (USING)?
		if( s->class <> FB_SYMBCLASS_NSIMPORT ) then
			symbDelFromHash( s )
		else
			symbNamespaceRemove( s, TRUE )
		end if

		s = s->prev
	loop

end sub
