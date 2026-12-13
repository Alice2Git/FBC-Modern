' TEST_MODE : COMPILE_AND_RUN_OK

'' A BOOLEAN whose type carries the CONST bit must behave exactly like a plain
'' one.  -gen gcc compared the vreg's dtype with FB_DATATYPE_BOOLEAN exactly, so
'' for a const boolean (a CONST variable, a field read through a CONST pointer
'' or a BYREF AS CONST parameter, a CONST operator []) it emitted bitwise NOT --
'' 'not true' stayed true -- and converted true to 1 instead of -1.  The gas
'' backends were always right.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

type Obj
	as long a
	as boolean t
	as boolean f
end type

dim shared as const boolean gTrue = true
dim shared as const boolean gFalse = false

sub CheckByConstRef( byref o as const Obj )
	assert_( (not o.t) = false )
	assert_( (not o.f) = true )
	assert_( cint( o.t ) = -1 )
	assert_( cint( o.f ) = 0 )
	assert_( (o.t eqv o.t) = true )
	assert_( (o.t eqv o.f) = false )
	assert_( (o.f imp o.t) = true )
	assert_( (o.t imp o.f) = false )
end sub

dim as Obj o
o.a = 5
o.t = true
o.f = false

dim as const Obj ptr cp = @o
dim as const boolean ct = true
dim as const boolean cf = false

'' NOT
assert_( (not cp->t) = false )
assert_( (not cp->f) = true )
assert_( (not ct) = false )
assert_( (not cf) = true )
assert_( (not gTrue) = false )
assert_( (not gFalse) = true )

'' boolean -> integer / float: true is -1
dim as integer i = cp->t
assert_( i = -1 )
dim as long l = ct
assert_( l = -1 )
dim as double d = cp->t
assert_( d = -1 )
assert_( cint( gTrue ) = -1 )
assert_( cint( cp->f ) = 0 )

'' integer -> boolean from a const source
dim as const long cfive = 5
dim as boolean b = cfive
assert_( b = true )
b = cp->a
assert_( b = true )

'' EQV / IMP
assert_( (cp->t eqv cp->t) = true )
assert_( (cp->f eqv cp->f) = true )
assert_( (cp->t eqv cp->f) = false )
assert_( (cp->t imp cp->f) = false )
assert_( (cp->f imp cp->f) = true )

'' a const boolean initializer is stored as 1, not -1
assert_( *cast( const ubyte ptr, @gTrue ) = 1 )
assert_( *cast( const ubyte ptr, @ct ) = 1 )

'' branches on a negated const boolean
dim as long taken = 0
if( not cp->t ) then taken = 1
assert_( taken = 0 )
if( not cp->f ) then taken = 2
assert_( taken = 2 )

CheckByConstRef( o )

'' a const boolean read back through memory: BYREF and BYVAL
sub CheckTrue( byref b as const boolean, byval v as boolean )
	assert_( b = true )
	assert_( (not b) = false )
	assert_( cint( b ) = -1 )
	assert_( (b xor true) = false )
	assert_( v = true )
	assert_( (not v) = false )
	assert_( cint( v ) = -1 )
end sub

static as const boolean st = true
CheckTrue( ct, ct )
CheckTrue( st, st )
CheckTrue( gTrue, gTrue )
CheckTrue( cp->t, cp->t )
