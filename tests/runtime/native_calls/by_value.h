struct Record { int value; };
union Choice { int i; float f; };
typedef float Vec4 __attribute__((vector_size(16)));

int accept_record(struct Record value);
union Choice return_choice(void);
int accept_choice(union Choice value);
Vec4 return_vector(void);
int accept_complex(double _Complex value);
int accept_pointer(struct Record *value);
