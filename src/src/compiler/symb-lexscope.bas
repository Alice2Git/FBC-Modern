'' ce se vede într-un corp reluat la nivel de modul (generic sau lambda)


#include once "fb.bi"
#include once "fbint.bi"
#include once "parser.bi"
#include once "list.bi"

'' Un corp reluat vede numele de unde a fost SCRIS, nu pe cele de unde e cerut:
''
''     type G : a( 0 to 9 ) as long : end type
''     type H( of T ) : g as G : v as T : end type
''     namespace U
''     sub P( )
''         type G : a as byte : end type
''         dim h as H( of ubyte )           '' h.g e G-ul global
''     end sub
''     end namespace
''
'' Până la reparația asta reluarea doar adăuga namespace-ul genericului la
'' căutare, după cel global; tot ce era deschis la apelant rămânea în față: tipul,
'' constanta sau variabila locală, namespace-ul lui, USING-urile lui.
''
'' La intrare se scot din căutare:
''   - numele locale ale procedurii și ale SCOPE-urilor deschise;
''   - tipurile locale ale lambda-ului în curs (FB_SITETYPES);
''   - namespace-urile și tipurile deschise, cu tot cu USING-urile lor;
'' apoi se pune contextul corpului (FB_LEXENV) și tipurile lui locale.  Namespace-
'' urile se pun ca și cum ar fi deschise, deci înaintea numelor globale.
''
'' La ieșire totul se desface în ordine inversă dintr-un jurnal și fiecare nod
'' ajunge exact unde a fost.  Nu e pedanterie: instrucțiunea întreruptă are
'' token-uri deja citite, fiecare cu lanțul lui (FBTOKEN.sym_chain), iar un nume
'' importat dă direct nodul din imphashtb.  De aceea nodurile de import ale
'' apelantului se desprind și se leagă la loc, nu se șterg și se fac din nou.

enum
	UNDO_HIDE                                   '' simbol scos din hash
	UNDO_SHOW                                   '' simbol pus în hash
	UNDO_IMPORTDEC                              '' un USING mai puțin
	UNDO_IMPORTINC                              '' un USING în plus
	UNDO_UNNEST                                 '' namespace scos din cele deschise
	UNDO_NEST                                   '' namespace deschis
end enum

type FB_SCOPEUNDO
	kind            as integer
	sym             as FBSYMBOL ptr
	nestimports     as FB_NESTIMPORTS           '' UNNEST: cum era deschis
	head            as FBSYMCHAIN ptr           '' nodurile de import desprinse
	tail            as FBSYMCHAIN ptr
	prev            as FB_SCOPEUNDO ptr
end type

private function hLog _
	( _
		byref ls as FB_LEXSCOPE, _
		byval kind as integer, _
		byval sym as FBSYMBOL ptr _
	) as FB_SCOPEUNDO ptr

	dim as FB_SCOPEUNDO ptr n = xcallocate( sizeof( FB_SCOPEUNDO ) )
	n->kind = kind
	n->sym = sym
	n->prev = ls.undo
	ls.undo = n

	function = n
end function

'' Pune un simbol în hash: după vecinul reținut în hash.prev (symbDelFromHash îl
'' lasă neatins), sau în capul lanțului.
private sub hLinkToHash( byval s as FBSYMBOL ptr )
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
end sub

private sub hHide( byref ls as FB_LEXSCOPE, byval s as FBSYMBOL ptr )
	if( s->hash.item <> NULL ) then
		hLog( ls, UNDO_HIDE, s )
		symbDelFromHash( s )
	end if
end sub

private sub hImportInc( byref ls as FB_LEXSCOPE, byval ns as FBSYMBOL ptr )
	if( symbGetCompExt( ns ) = NULL ) then
		symbGetCompExt( ns ) = symbCompAllocExt( )
	end if

	hLog( ls, UNDO_IMPORTINC, ns )
	symbGetCompExt( ns )->cnt += 1
	if( symbGetCompExt( ns )->cnt = 1 ) then
		symbHashListInsertNamespace( ns, symbGetCompSymbTb( ns ).head )
	end if
end sub

private sub hImportDec( byref ls as FB_LEXSCOPE, byval ns as FBSYMBOL ptr )
	dim as FB_SCOPEUNDO ptr n = hLog( ls, UNDO_IMPORTDEC, ns )
	symbGetCompExt( ns )->cnt -= 1
	if( symbGetCompExt( ns )->cnt = 0 ) then
		symbHashListDetachNamespace( ns, n->head, n->tail )
	end if
end sub

'' USING-ul (sau ENUM-ul fără EXPLICIT) e scris într-o procedură sau într-un
'' SCOPE?  Atunci e doar al ei, deși stă și pe lista namespace-ului ei.
private function hIsLocalImport( byval imp_ as FBSYMBOL ptr ) as integer
	dim as FBSYMBOL ptr owner = imp_->symtb->owner

	if( owner <> NULL ) then
		select case( symbGetClass( owner ) )
		case FB_SYMBCLASS_PROC, FB_SYMBCLASS_SCOPE
			return TRUE
		end select
	end if

	function = FALSE
end function

private sub hImportsOf _
	( _
		byref ls as FB_LEXSCOPE, _
		byval ns as FBSYMBOL ptr, _
		byval nestimports as FB_NESTIMPORTS, _
		byval isinc as integer _
	)

	if( (nestimports = FB_NESTIMPORTS_NONE) orelse (symbGetCompExt( ns ) = NULL) ) then
		exit sub
	end if

	dim as FBSYMBOL ptr imp_ = symbGetCompImportHead( ns )
	while( imp_ <> NULL )
		dim as FBSYMBOL ptr imp_ns = symbGetImportNamespc( imp_ )

		'' NULL după ce s-a închis scope-ul USING-ului (symbNamespaceRemove)
		if( imp_ns <> NULL ) then
			if( (nestimports = FB_NESTIMPORTS_ALL) orelse (hIsLocalImport( imp_ ) = FALSE) ) then
				if( isinc ) then
					hImportInc( ls, imp_ns )
				else
					hImportDec( ls, imp_ns )
				end if
			end if
		end if

		imp_ = symbGetImportNext( imp_ )
	wend

end sub

'' Scoate ultimul namespace deschis.
private sub hUnnest( byref ls as FB_LEXSCOPE )
	dim as FBHASHTB ptr hashtb = symb.hashlist.tail
	dim as FBSYMBOL ptr ns = hashtb->owner

	hImportsOf( ls, ns, hashtb->nestimports, FALSE )

	hLog( ls, UNDO_UNNEST, ns )->nestimports = hashtb->nestimports
	symbGetCompExt( ns )->cnt -= 1
	symbHashListDel( hashtb )

	'' un USING de altundeva îl ține vizibil, ca în symbNestEnd
	if( symbGetCompExt( ns )->cnt <> 0 ) then
		symbHashListInsertNamespace( ns, symbGetCompSymbTb( ns ).head )
	end if
end sub

private sub hNest( byref ls as FB_LEXSCOPE, byval ns as FBSYMBOL ptr )
	dim as FBHASHTB ptr hashtb = @symbGetCompHashTb( ns )

	if( symbGetCompExt( ns ) = NULL ) then
		symbGetCompExt( ns ) = symbCompAllocExt( )
	end if

	dim as FB_SCOPEUNDO ptr n = hLog( ls, UNDO_NEST, ns )
	if( symbGetCompExt( ns )->cnt <> 0 ) then
		symbHashListDetachNamespace( ns, n->head, n->tail )
	end if
	symbGetCompExt( ns )->cnt += 1
	symbHashListAdd( hashtb )
	hashtb->nestimports = FB_NESTIMPORTS_DECL

	hImportsOf( ls, ns, FB_NESTIMPORTS_DECL, TRUE )
end sub

private sub hUndo( byval n as FB_SCOPEUNDO ptr )
	dim as FBSYMBOL ptr s = n->sym

	select case as const( n->kind )
	case UNDO_HIDE
		hLinkToHash( s )

	case UNDO_SHOW
		symbDelFromHash( s )

	case UNDO_IMPORTDEC
		symbGetCompExt( s )->cnt += 1
		symbHashListAttachNamespace( s, n->head, n->tail )

	case UNDO_IMPORTINC
		symbGetCompExt( s )->cnt -= 1
		if( symbGetCompExt( s )->cnt = 0 ) then
			symbHashListRemoveNamespace( s )
		end if

	case UNDO_UNNEST
		if( symbGetCompExt( s )->cnt <> 0 ) then
			symbHashListRemoveNamespace( s )
		end if
		symbGetCompExt( s )->cnt += 1
		symbHashListAdd( @symbGetCompHashTb( s ) )
		symbGetCompHashTb( s ).nestimports = n->nestimports

	case UNDO_NEST
		symbHashListDel( @symbGetCompHashTb( s ) )
		symbGetCompExt( s )->cnt -= 1
		symbHashListAttachNamespace( s, n->head, n->tail )

	end select
end sub

'' Numele locale vizibile acum.  Fiecare tabelă de la coadă, întâi scope-ul
'' interior: invers față de cum au intrat în hash.
private sub hHideLocals( byref ls as FB_LEXSCOPE )
	dim as FBSYMBOLTB ptr tb = symbGetCurrentSymTb( )

	do
		dim as FBSYMBOL ptr owner = tb->owner
		if( owner = NULL ) then
			exit do
		end if

		select case( symbGetClass( owner ) )
		case FB_SYMBCLASS_SCOPE, FB_SYMBCLASS_PROC
			'' codul de la nivel de modul e și el o procedură, dar numele lui
			'' sunt globale
			if( symbGetClass( owner ) = FB_SYMBCLASS_PROC ) then
				if( (owner->stats and (FB_SYMBSTATS_MAINPROC or FB_SYMBSTATS_MODLEVELPROC)) <> 0 ) then
					exit do
				end if
			end if

			dim as FBSYMBOL ptr s = tb->tail
			while( s <> NULL )
				if( symbGetClass( s ) = FB_SYMBCLASS_NSIMPORT ) then
					'' într-un namespace pleacă odată cu el (hUnnest)
					if( symbGetImportNamespc( s ) <> NULL ) then
						if( symbGetExportNamespc( s ) = @symbGetGlobalNamespc( ) ) then
							hImportDec( ls, symbGetImportNamespc( s ) )
						end if
					end if
				else
					hHide( ls, s )
				end if
				s = s->prev
			wend

			if( symbGetClass( owner ) = FB_SYMBCLASS_PROC ) then
				exit do
			end if

		case FB_SYMBCLASS_STRUCT, FB_SYMBCLASS_ENUM
			'' un câmp dintr-un TYPE declarat în procedură

		case else
			exit do
		end select

		tb = owner->symtb
	loop while( tb <> NULL )

end sub

'' Un TYPE din context (lambda scris într-o metodă) nu se deschide ca un namespace:
'' corpul nu e o metodă, deci un câmp nu trebuie să ascundă o variabilă globală cu
'' același nume.  Membrii se văd ca după un USING.
private sub hPushEnvNamespc( byref ls as FB_LEXSCOPE, byval ns as FBSYMBOL ptr )
	if( (ns = NULL) orelse (ns = @symbGetGlobalNamespc( )) ) then
		exit sub
	end if

	hPushEnvNamespc( ls, symbGetNamespace( ns ) )

	if( symbIsNamespace( ns ) ) then
		'' de două ori în listă ar face-o circulară
		dim as FBHASHTB ptr hashtb = symb.hashlist.tail
		while( hashtb <> NULL )
			if( hashtb->owner = ns ) then
				exit sub
			end if
			hashtb = hashtb->prev
		wend
		hNest( ls, ns )
	else
		hImportInc( ls, ns )
		hImportsOf( ls, ns, FB_NESTIMPORTS_DECL, TRUE )
	end if
end sub

private sub hPushEnv( byref ls as FB_LEXSCOPE, byval env_ as FB_LEXENV ptr )
	if( env_ <> NULL ) then
		hPushEnv( ls, env_->parent )
		hPushEnvNamespc( ls, env_->ns )
	end if
end sub

'' TYPE-urile puse de hPushEnv; namespace-urile sunt printre cele deschise.
private sub hPopEnvTypes( byref ls as FB_LEXSCOPE, byval env_ as FB_LEXENV ptr )
	while( env_ <> NULL )
		dim as FBSYMBOL ptr ns = env_->ns
		while( (ns <> NULL) andalso (ns <> @symbGetGlobalNamespc( )) )
			if( symbIsNamespace( ns ) = FALSE ) then
				hImportsOf( ls, ns, FB_NESTIMPORTS_DECL, FALSE )
				hImportDec( ls, ns )
			end if
			ns = symbGetNamespace( ns )
		wend
		env_ = env_->parent
	wend
end sub

private sub hHideSiteTypes( byref ls as FB_LEXSCOPE, byval sitetypes as FB_SITETYPES ptr )
	if( sitetypes = NULL ) then
		exit sub
	end if

	dim as FB_SITETYPE ptr n = sitetypes->tail
	while( n <> NULL )
		if( symbIsEnum( n->sym ) ) then
			hImportDec( ls, n->sym )
		else
			hHide( ls, n->sym )
		end if
		n = n->prev
	wend
end sub

private sub hShowSiteTypes( byref ls as FB_LEXSCOPE, byval sitetypes as FB_SITETYPES ptr )
	if( sitetypes = NULL ) then
		exit sub
	end if

	dim as FB_SITETYPE ptr n = sitetypes->head
	while( n <> NULL )
		dim as FBSYMBOL ptr s = n->sym
		if( symbIsEnum( s ) ) then
			hImportInc( ls, s )
		elseif( s->hash.item = NULL ) then
			hLog( ls, UNDO_SHOW, s )
			s->hash.prev = NULL
			hLinkToHash( s )

			'' tipul putea fi incomplet când a fost scris lambda-ul
			select case( symbGetType( s ) )
			case FB_DATATYPE_STRUCT, FB_DATATYPE_ENUM
				s->lgt = symbCalcLen( symbGetFullType( s ), symbGetSubtype( s ) )
			end select
		end if
		n = n->next
	wend
end sub

'' Contextul locului curent, pentru un corp scris aici și reluat mai târziu.
''
'' Un corp reluat e parsat în namespace-ul global (lambda) sau în cel al
'' instanțierii (generic), care nu spun unde a fost scris: contextul reluării în
'' curs rămâne deci părinte, altfel un lambda din alt lambda n-ar mai vedea
'' namespace-ul în care sunt scrise amândouă.
function symbNewLexEnv( ) as FB_LEXENV ptr
	if( symbIsGlobalNamespc( ) ) then
		return symb.lexenv
	end if

	dim as FB_LEXENV ptr env_ = xcallocate( sizeof( FB_LEXENV ) )
	env_->ns = symbGetCurrentNamespc( )
	env_->parent = symb.lexenv

	function = env_
end function

'' De chemat cât tabela de simboluri curentă e încă a apelantului.
sub symbEnterLexScope _
	( _
		byref ls as FB_LEXSCOPE, _
		byval env_ as FB_LEXENV ptr, _
		byval sitetypes as FB_SITETYPES ptr _
	)

	ls.lexenv = symb.lexenv
	ls.sitetypes = symb.sitetypes
	ls.undo = NULL

	hHideLocals( ls )
	hHideSiteTypes( ls, symb.sitetypes )
	hPopEnvTypes( ls, symb.lexenv )

	'' primul e mereu namespace-ul global
	while( symb.hashlist.tail <> symb.hashlist.head )
		hUnnest( ls )
	wend

	hPushEnv( ls, env_ )
	hShowSiteTypes( ls, sitetypes )

	symb.lexenv = env_
	symb.sitetypes = sitetypes
end sub

sub symbLeaveLexScope( byref ls as FB_LEXSCOPE )
	while( ls.undo <> NULL )
		dim as FB_SCOPEUNDO ptr n = ls.undo
		hUndo( n )
		ls.undo = n->prev
		deallocate( n )
	wend

	symb.lexenv = ls.lexenv
	symb.sitetypes = ls.sitetypes
end sub
