
Entity :: struct
{
	ID: u32;
	Name: string = "";
}

EntityInit :: (self: *Entity, name: string = "")
{
	self.ID = cast,trunc(u32) random_get();
	self.Name = name;
}

#import "Random";
