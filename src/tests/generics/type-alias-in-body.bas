' TEST_MODE : COMPILE_AND_RUN_OK

'' Un alias de tip declarat în corpul unui TYPE generic: 'type A as T'.
''
'' Capturarea corpului lua 'type A' drept începutul unui TYPE imbricat și căuta un
'' 'end type' în plus: error 338, 'Unbalanced block in generic body'. Într-un TYPE
'' obișnuit aceeași declarație mergea.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

type Pair( of A, B )
	a as A
	b as B
end type

type Box( of T )
	type Elem as T
	type ElemPtr as T ptr, Both as Pair( of T, short )
	type Again as Elem : type Fn as function( byval x as T ) as T

	'' blocurile adevărate se numără în continuare
	type Inner
		type InElem as T
		w as InElem
	end type
	union
		u1 as Elem
		u2 as byte
	end union
	enum Kind
		first = 3
	end enum

	v as Again
	p as ElemPtr
	both_ as Both
	inn as Inner
	f as Fn

	declare function Twice( byval x as Elem ) as Elem
private:
	type Hidden as T
	h as Hidden
end type

function Box( of T ).Twice( byval x as Elem ) as Elem
	dim q as Hidden = x
	this.h = q
	return this.h + q
end function

union Un( of T )
	type Elem as T
	a as Elem
	b as byte
end union

'' 'type as' rămâne un câmp cu numele 'type'
type Kw( of T )
	type as T
	b as byte
end type

function Inc( byval x as long ) as long
	return x + 1
end function

sub test( )
	dim b as Box( of long )
	b.v = 5
	b.p = @b.v
	b.both_.a = 70000
	b.both_.b = 6
	b.inn.w = 7
	b.u1 = &h0102
	b.f = @Inc
	assert_( *b.p = 5 )
	assert_( b.both_.a = 70000 )
	assert_( sizeof( b.both_.b ) = 2 )
	assert_( b.inn.w = 7 )
	assert_( b.u2 = 2 )
	assert_( b.f( 1 ) = 2 )
	assert_( b.Twice( 21 ) = 42 )

	'' alt argument, alt tip
	dim d as Box( of double )
	d.v = 1.5
	assert_( sizeof( d.v ) = 8 )
	assert_( sizeof( d.inn.w ) = 8 )
	assert_( d.Twice( 0.25 ) = 0.5 )

	dim s as Box( of short )
	assert_( sizeof( s.v ) = 2 )

	dim u as Un( of longint )
	assert_( sizeof( u.a ) = 8 )
	assert_( sizeof( u ) = 8 )

	dim k as Kw( of long )
	k.type = 77
	assert_( k.type = 77 )
	assert_( sizeof( k.type ) = 4 )
end sub

test( )
