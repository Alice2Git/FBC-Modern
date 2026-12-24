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

'' ---- tipurile locale văzute de un lambda ----

private sub hAddSiteType _
	( _
		byref list as FB_SITETYPES ptr, _
		byval sym as FBSYMBOL ptr _
	)

	if( list = NULL ) then
		list = xcallocate( sizeof( FB_SITETYPES ) )
	end if

	dim as FB_SITETYPE ptr n = xcallocate( sizeof( FB_SITETYPE ) )
	n->sym = sym
	n->prev = list->tail
	if( list->tail <> NULL ) then
		list->tail->next = n
	else
		list->head = n
	end if
	list->tail = n

end sub

'' Un TYPEDEF global cu numele dat, care nu e încă în hash.
''
'' Un nume nou, nu simbolul local: hash.tb al simbolului spune și namespace-ul lui
'' (symbGetNamespace), deci mutat în alt hash s-ar numi altfel în codul generat.
private sub hAddSiteTypedef _
	( _
		byref list as FB_SITETYPES ptr, _
		byval id as const zstring ptr, _
		byval dtype as integer, _
		byval subtype as FBSYMBOL ptr, _
		byval src as FBSYMBOL ptr _
	)

	dim as FBSYMBOL ptr glob = @symbGetGlobalNamespc( )
	dim as FBSYMBOL ptr t = symbNewSymbol( FB_SYMBOPT_NONE, NULL, _
	                                       @symbGetGlobalTb( ), _
	                                       @symbGetCompHashTb( glob ), _
	                                       FB_SYMBCLASS_TYPEDEF, id, NULL, _
	                                       dtype, subtype, _
	                                       FB_SYMBATTRIB_NONE, FB_PROCATTRIB_NONE )
	t->scope = FB_MAINSCOPE
	t->hash.index = hashHash( t->id.name )
	t->stats or= FB_SYMBSTATS_SITETYPE

	'' un alias: 'zstring * 8' nu se vede în dtype
	if( symbGetClass( src ) = FB_SYMBCLASS_TYPEDEF ) then
		t->lgt = src->lgt
		t->stats or= src->stats and FB_SYMBSTATS_FIXLENSTR
	end if

	hAddSiteType( list, t )

end sub

'' Tipurile dintr-o tabelă locală și, înaintea lor, din cele care o conțin.
private sub hAddSiteTypesFromTb _
	( _
		byref list as FB_SITETYPES ptr, _
		byval tb as FBSYMBOLTB ptr _
	)

	dim as FBSYMBOL ptr owner = tb->owner
	if( owner = NULL ) then
		exit sub
	end if

	select case( symbGetClass( owner ) )
	case FB_SYMBCLASS_SCOPE
		hAddSiteTypesFromTb( list, owner->symtb )
	case FB_SYMBCLASS_PROC
	case else
		exit sub
	end select

	dim as FBSYMBOL ptr s = tb->head
	while( s <> NULL )
		select case as const( symbGetClass( s ) )
		case FB_SYMBCLASS_STRUCT
			'' fără tipurile interne, care nu sunt în hash
			if( s->hash.item <> NULL ) then
				hAddSiteTypedef( list, symbGetName( s ), FB_DATATYPE_STRUCT, s, s )
			end if

		case FB_SYMBCLASS_ENUM
			if( s->hash.item <> NULL ) then
				hAddSiteTypedef( list, symbGetName( s ), FB_DATATYPE_ENUM, s, s )
			end if

		case FB_SYMBCLASS_TYPEDEF
			if( s->hash.item <> NULL ) then
				hAddSiteTypedef( list, symbGetName( s ), symbGetFullType( s ), symbGetSubtype( s ), s )
			end if

		case FB_SYMBCLASS_NSIMPORT
			'' constantele unui ENUM care nu e EXPLICIT
			dim as FBSYMBOL ptr ns = symbGetImportNamespc( s )
			if( ns <> NULL ) then
				if( symbIsEnum( ns ) ) then
					hAddSiteType( list, ns )
				end if
			end if
		end select

		s = s->next
	wend

end sub

'' Tipurile locale vizibile acum, sau NULL dacă nu e niciunul.
''
'' Un lambda scris în corpul altuia le vede și pe cele văzute de acesta: ele vin
'' primele, ca un tip declarat în corp să le ascundă.
function symbNewSiteTypes( ) as FB_SITETYPES ptr
	dim as FB_SITETYPES ptr list = NULL

	if( symb.sitetypes <> NULL ) then
		dim as FB_SITETYPE ptr n = symb.sitetypes->head
		while( n <> NULL )
			if( symbIsEnum( n->sym ) ) then
				hAddSiteType( list, n->sym )
			else
				hAddSiteTypedef( list, symbGetName( n->sym ), _
				                 symbGetFullType( n->sym ), symbGetSubtype( n->sym ), n->sym )
			end if
			n = n->next
		wend
	end if

	hAddSiteTypesFromTb( list, symbGetCurrentSymTb( ) )

	function = list
end function

'' Pune un nume în hash: după vecinul reținut în hash.prev, sau în capul lanțului.
private sub hShowSiteTypedef( byval s as FBSYMBOL ptr )
	dim as FBSYMBOL ptr prv = s->hash.prev, nxt = any

	if( prv <> NULL ) then
		nxt = prv->hash.next
		prv->hash.next = s
		s->hash.item = prv->hash.item
	else
		nxt = hashLookupEx( @s->hash.tb->tb, s->id.name, s->hash.index )
		if( nxt <> NULL ) then
			s->hash.item = nxt->hash.item
			s->hash.item->data = s
			s->hash.item->name = s->id.name
		else
			s->hash.item = hashAdd( @s->hash.tb->tb, s->id.name, s, s->hash.index )
		end if
	end if

	s->hash.next = nxt
	if( nxt <> NULL ) then
		nxt->hash.prev = s
	end if

	'' tipul putea fi incomplet când a fost scris lambda-ul
	select case( symbGetType( s ) )
	case FB_DATATYPE_STRUCT, FB_DATATYPE_ENUM
		s->lgt = symbCalcLen( symbGetFullType( s ), symbGetSubtype( s ) )
	end select

end sub

'' Face vizibile tipurile din listă (NULL = niciunul) în locul celor de până acum,
'' pe care le întoarce.
''
'' isrestore: o reluare imbricată s-a terminat și se revine la lista de dinainte.
'' Fiecare nume se pune atunci exact de unde a fost scos, nu în capul lanțului, ca
'' parametrii și variabilele lambda-ului cu același nume să rămână înaintea lui.
function symbSetSiteTypes _
	( _
		byval sitetypes as FB_SITETYPES ptr, _
		byval isrestore as integer _
	) as FB_SITETYPES ptr

	dim as FB_SITETYPES ptr old = symb.sitetypes

	function = old

	if( old = sitetypes ) then
		exit function
	end if

	'' în ordine inversă față de cum sunt puse, deci la revenire fiecare nume își
	'' regăsește vecinul din lanț (symbDelFromHash lasă hash.prev neatins)
	if( old <> NULL ) then
		dim as FB_SITETYPE ptr n = old->tail
		while( n <> NULL )
			if( symbIsEnum( n->sym ) ) then
				symbNamespaceSearchPop( n->sym )
			else
				symbDelFromHash( n->sym )
			end if
			n = n->prev
		wend
	end if

	symb.sitetypes = sitetypes

	if( sitetypes <> NULL ) then
		dim as FB_SITETYPE ptr n = sitetypes->head
		while( n <> NULL )
			if( symbIsEnum( n->sym ) ) then
				symbNamespaceSearchPush( n->sym )
			else
				if( isrestore = FALSE ) then
					n->sym->hash.prev = NULL
				end if
				hShowSiteTypedef( n->sym )
			end if
			n = n->next
		wend
	end if

end function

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
