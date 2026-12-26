'' tabela de atribute: ce s-a scris între '[' și ']' înaintea unei declarații
''
'' Atributele nu stau în FBSYMBOL, ci într-o tabelă separată, găsită după adresa
'' simbolului. Simbolul are doar un bit, FB_SYMBSTATS_HASATTRIBS: marea
'' majoritate a simbolurilor nu au atribute, deci nu plătesc nici memorie, nici
'' o căutare. Parsarea e în parser-attrib.bas.
''
'' chng: dec/2026 written

#include once "fb.bi"
#include once "fbint.bi"
#include once "symb.bi"
#include once "parser.bi"
#include once "list.bi"

'' putere a lui 2
const ATTRIBHASH_NODES = 256

'' un atribut legat de un simbol
type FB_ATTRIBLINK
	sym         as FBSYMBOL ptr
	attrib      as FB_ATTRIB ptr
	next        as FB_ATTRIBLINK ptr            '' următorul din același bucket
end type

type SYMBATTRIBCTX
	inited      as integer
	attriblist  as TLIST                        '' of FB_ATTRIB
	linklist    as TLIST                        '' of FB_ATTRIBLINK
	typehead    as FB_ATTRIBTYPE ptr            '' atributele declarate în program
	hashtb(0 to ATTRIBHASH_NODES-1) as FB_ATTRIBLINK ptr
end type

dim shared as SYMBATTRIBCTX attribctx

private sub hInit( )
	if( attribctx.inited ) then
		exit sub
	end if

	listInit( @attribctx.attriblist, 32, len( FB_ATTRIB ), LIST_FLAGS_NOCLEAR )
	listInit( @attribctx.linklist, 32, len( FB_ATTRIBLINK ), LIST_FLAGS_NOCLEAR )
	for i as integer = 0 to ATTRIBHASH_NODES-1
		attribctx.hashtb(i) = NULL
	next
	attribctx.typehead = NULL
	attribctx.inited = TRUE
end sub

sub symbAttribEnd( )
	if( attribctx.inited = FALSE ) then
		exit sub
	end if

	dim as FB_ATTRIB ptr a = listGetHead( @attribctx.attriblist )
	while( a )
		ZstrFree( a->text )
		deallocate( a->args )
		a = listGetNext( a )
	wend

	while( attribctx.typehead )
		dim as FB_ATTRIBTYPE ptr t = attribctx.typehead
		attribctx.typehead = t->next
		while( t->fieldhead )
			dim as FB_ATTRIBFIELD ptr f = t->fieldhead
			t->fieldhead = f->next
			ZstrFree( f->name )
			deallocate( f )
		wend
		deallocate( t )
	wend

	listEnd( @attribctx.linklist )
	listEnd( @attribctx.attriblist )
	attribctx.inited = FALSE
end sub

private function hBucket( byval sym as FBSYMBOL ptr ) as integer
	function = (cuint( sym ) shr 4) and (ATTRIBHASH_NODES - 1)
end function

'' Un atribut nou, încă nelegat de un simbol. Nodul trăiește până la sfârșitul
'' modulului: instanțele unui generic folosesc aceleași noduri ca genericul.
function symbNewAttrib _
	( _
		byval id as FB_ATTRIBID, _
		byval linenum as integer _
	) as FB_ATTRIB ptr

	hInit( )

	dim as FB_ATTRIB ptr a = listNewNode( @attribctx.attriblist )
	a->id = id
	a->atype = NULL
	a->args = NULL
	a->text = NULL
	a->linenum = linenum
	a->next = NULL

	function = a
end function

function symbFindAttribInList _
	( _
		byval attribs as FB_ATTRIB ptr, _
		byval id as FB_ATTRIBID, _
		byval atype as FB_ATTRIBTYPE ptr _
	) as FB_ATTRIB ptr

	while( attribs )
		if( (attribs->id = id) andalso (attribs->atype = atype) ) then
			return attribs
		end if
		attribs = attribs->next
	wend

	function = NULL
end function

function symbFindAttrib _
	( _
		byval sym as FBSYMBOL ptr, _
		byval id as FB_ATTRIBID, _
		byval atype as FB_ATTRIBTYPE ptr _
	) as FB_ATTRIB ptr

	function = NULL

	if( (sym->stats and FB_SYMBSTATS_HASATTRIBS) = 0 ) then
		exit function
	end if

	dim as FB_ATTRIBLINK ptr n = attribctx.hashtb(hBucket( sym ))
	while( n )
		if( (n->sym = sym) andalso (n->attrib->id = id) andalso (n->attrib->atype = atype) ) then
			return n->attrib
		end if
		n = n->next
	wend
end function

'' Are vreun atribut declarat în program? Cele ale compilatorului nu contează.
function symbHasUserAttribs( byval sym as FBSYMBOL ptr ) as integer
	function = FALSE

	if( (sym->stats and FB_SYMBSTATS_HASATTRIBS) = 0 ) then
		exit function
	end if

	dim as FB_ATTRIBLINK ptr n = attribctx.hashtb(hBucket( sym ))
	while( n )
		if( (n->sym = sym) andalso (n->attrib->atype <> NULL) ) then
			return TRUE
		end if
		n = n->next
	wend
end function

'' ---- atribute declarate în program ----

function symbNewAttribType( byval sym as FBSYMBOL ptr ) as FB_ATTRIBTYPE ptr
	hInit( )

	dim as FB_ATTRIBTYPE ptr t = xcallocate( sizeof( FB_ATTRIBTYPE ) )
	t->sym = sym
	t->next = attribctx.typehead
	attribctx.typehead = t

	function = t
end function

'' NULL dacă 'sym' nu e un atribut. Un program are puține, deci ajunge o listă.
function symbFindAttribType( byval sym as FBSYMBOL ptr ) as FB_ATTRIBTYPE ptr
	function = NULL

	if( attribctx.inited = FALSE ) then
		exit function
	end if

	dim as FB_ATTRIBTYPE ptr t = attribctx.typehead
	while( t )
		if( t->sym = sym ) then
			return t
		end if
		t = t->next
	wend
end function

'' NULL dacă atributul are deja un câmp cu numele acesta.
function symbAddAttribField _
	( _
		byval atype as FB_ATTRIBTYPE ptr, _
		byval id as const zstring ptr, _
		byval dtype as integer, _
		byval subtype as FBSYMBOL ptr _
	) as FB_ATTRIBFIELD ptr

	dim as integer index = any
	if( symbFindAttribField( atype, id, index ) ) then
		return NULL
	end if

	dim as FB_ATTRIBFIELD ptr f = xcallocate( sizeof( FB_ATTRIBFIELD ) )
	f->name = ZstrAllocate( len( *id ) )
	*f->name = ucase( *id )
	f->dtype = dtype
	f->subtype = subtype

	if( atype->fieldtail ) then
		atype->fieldtail->next = f
	else
		atype->fieldhead = f
	end if
	atype->fieldtail = f
	atype->fields += 1

	function = f
end function

function symbFindAttribField _
	( _
		byval atype as FB_ATTRIBTYPE ptr, _
		byval id as const zstring ptr, _
		byref index as integer _
	) as FB_ATTRIBFIELD ptr

	dim as string ucid = ucase( *id )
	dim as FB_ATTRIBFIELD ptr f = atype->fieldhead

	index = 0
	while( f )
		if( *f->name = ucid ) then
			return f
		end if
		index += 1
		f = f->next
	wend

	function = NULL
end function

'' Leagă atributul de simbol. Dacă îl are deja -- o procedură cu atributul și pe
'' DECLARE, și pe corp -- rămâne primul.
sub symbAddAttrib( byval sym as FBSYMBOL ptr, byval attrib as FB_ATTRIB ptr )
	if( symbFindAttrib( sym, attrib->id, attrib->atype ) ) then
		exit sub
	end if

	dim as integer i = hBucket( sym )
	dim as FB_ATTRIBLINK ptr n = listNewNode( @attribctx.linklist )
	n->sym = sym
	n->attrib = attrib
	n->next = attribctx.hashtb(i)
	attribctx.hashtb(i) = n

	sym->stats or= FB_SYMBSTATS_HASATTRIBS
end sub

'' Trece atributele unui simbol și pe altul: de la un generic la instanța lui.
sub symbCopyAttribs( byval dst as FBSYMBOL ptr, byval src as FBSYMBOL ptr )
	if( (src->stats and FB_SYMBSTATS_HASATTRIBS) = 0 ) then
		exit sub
	end if

	'' symbAddAttrib( ) adaugă la începutul unui bucket, deci lista parcursă
	'' aici rămâne validă
	dim as FB_ATTRIBLINK ptr n = attribctx.hashtb(hBucket( src ))
	while( n )
		if( n->sym = src ) then
			symbAddAttrib( dst, n->attrib )
		end if
		n = n->next
	wend
end sub

'' Simbolul se șterge: adresa lui poate fi dată altui simbol.
sub symbDelAttribs( byval sym as FBSYMBOL ptr )
	if( ((sym->stats and FB_SYMBSTATS_HASATTRIBS) = 0) orelse _
	    (attribctx.inited = FALSE) ) then
		exit sub
	end if

	dim as FB_ATTRIBLINK ptr ptr p = @attribctx.hashtb(hBucket( sym ))
	while( *p )
		dim as FB_ATTRIBLINK ptr n = *p
		if( n->sym = sym ) then
			*p = n->next
			listDelNode( @attribctx.linklist, n )
		else
			p = @n->next
		end if
	wend

	sym->stats and= not FB_SYMBSTATS_HASATTRIBS
end sub

'' Numele unei proceduri, pentru avertismente. O metodă e numită prin tipul ei,
'' deci metoda unei instanțe apare ca 'OrmTable( of T ).FIND', nu cu namespace-ul
'' intern al instanței. O instanță a unei proceduri generice are doar un nume
'' intern, la fel ca tipul unui pointer la procedură: întoarce "", iar apelantul
'' alege altceva.
function symbProcNameForWarning( byval proc as FBSYMBOL ptr ) as string
	if( symbGetIsFuncPtr( proc ) orelse (*symbGetName( proc ) = "__FBGENPROC") ) then
		return ""
	end if

	var parent = symbGetNamespace( proc )
	if( symbIsStruct( parent ) ) then
		return symbTypeToStr( FB_DATATYPE_STRUCT, parent ) + "." + *symbGetName( proc )
	end if

	function = *symbGetFullProcName( proc )
end function

private function hSymbolNameForWarning( byval sym as FBSYMBOL ptr ) as string
	select case as const( symbGetClass( sym ) )
	case FB_SYMBCLASS_PROC
		dim as string res = symbProcNameForWarning( sym )
		if( (len( res ) = 0) andalso (sym->id.alias <> NULL) ) then
			res = *sym->id.alias
		end if
		return res

	case FB_SYMBCLASS_STRUCT
		return symbTypeToStr( FB_DATATYPE_STRUCT, sym )

	case FB_SYMBCLASS_ENUM
		return symbTypeToStr( FB_DATATYPE_ENUM, sym )

	case FB_SYMBCLASS_GENERIC
		return *genGenericName( sym )

	case FB_SYMBCLASS_FIELD
		'' un câmp dintr-un UNION anonim ține de tipul care are nume
		var parent = symbGetNamespace( sym )
		while( symbIsStruct( parent ) andalso symbGetUDTIsAnon( parent ) andalso _
		       (parent->udt.anonparent <> NULL) )
			parent = parent->udt.anonparent
		wend
		if( symbIsStruct( parent ) ) then
			return symbTypeToStr( FB_DATATYPE_STRUCT, parent ) + "." + *symbGetName( sym )
		end if

	case FB_SYMBCLASS_CONST
		var parent = symbGetNamespace( sym )
		if( symbIsEnum( parent ) andalso _
		    ((parent->attrib and FB_SYMBATTRIB_ANONYMOUS) = 0) ) then
			return symbTypeToStr( FB_DATATYPE_ENUM, parent ) + "." + *symbGetName( sym )
		end if
	end select

	function = *symbGetName( sym )
end function

'' Se parsează chiar acum ceva declarat [deprecated]? Atunci folosirea altor
'' simboluri [deprecated] nu se semnalează: codul vechi se poate sprijini pe cod
'' vechi, iar metodele unui tip vechi își pot numi tipul.
function symbInsideDeprecated( ) as integer
	'' antetul sau corpul declarației, înainte să existe simbolul
	if( parser.deprecated > 0 ) then
		return TRUE
	end if

	if( parser.currproc ) then
		if( symbFindAttrib( parser.currproc, FB_ATTRIBID_DEPRECATED ) ) then
			return TRUE
		end if
	end if

	dim as FBSYMBOL ptr ns = symbGetCurrentNamespc( )
	while( (ns <> NULL) andalso (ns <> @symbGetGlobalNamespc( )) )
		if( symbFindAttrib( ns, FB_ATTRIBID_DEPRECATED ) ) then
			return TRUE
		end if
		ns = symbGetNamespace( ns )
	wend

	function = FALSE
end function

'' Chemată din symbCheckDeprecated( ) doar pentru un simbol care are atribute.
sub symbWarnIfDeprecated( byval sym as FBSYMBOL ptr )
	dim as FB_ATTRIB ptr a = symbFindAttrib( sym, FB_ATTRIBID_DEPRECATED )
	if( a = NULL ) then
		exit sub
	end if

	if( symbInsideDeprecated( ) ) then
		exit sub
	end if

	dim as string msg = QUOTE + hSymbolNameForWarning( sym ) + QUOTE
	if( a->text ) then
		msg += ": " + *a->text
	end if

	errReportWarn( FB_WARNINGMSG_DEPRECATED, msg, FB_ERRMSGOPT_ADDCOMMA )
end sub
