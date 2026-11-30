
main :: () {
	glfwInitResult := glfwInit();

	if !glfwInitResult 
		print("GLFW initialization failed!\n");
	
	defer glfwTerminate();
	
	random_seed(cast,trunc(u64) to_nanoseconds(current_time_monotonic()));

	app: App;
	app.Width = 1080;
	app.Height = 720;
	app.WireframeMode = false;
	app.CursorDisabled = true;

	glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR, 4);
	glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR, 6);
	glfwWindowHint(GLFW_OPENGL_PROFILE, GLFW_OPENGL_CORE_PROFILE);
	glfwWindowHint(GLFW_RESIZABLE, GLFW_TRUE);

	app.Window = glfwCreateWindow(xx app.Width, xx app.Height, "Window", null, null);
	defer glfwDestroyWindow(app.Window);

	glfwMakeContextCurrent(app.Window);

	gl_load(*gl, glfwGetProcAddress.(*void));


	glfwSetWindowUserPointer(app.Window, *app);
	glfwSetFramebufferSizeCallback(app.Window, _FramebufferCallback);
	glfwSetCursorPosCallback(app.Window, _CursorPosCallback);
	glfwSetKeyCallback(app.Window, _KeyCallback);
	glfwSetMouseButtonCallback(app.Window, _MouseButtonCallback);

	glViewport(0, 0, app.Width, app.Height);

	glEnable(GL_DEPTH_TEST);
	glEnable(GL_STENCIL_TEST);
	glfwSetInputMode(app.Window, GLFW_CURSOR, GLFW_CURSOR_DISABLED);

	// imgui setup
	imGuiContext := CreateContext();
	
	imGuiIO := GetIO();
	imGuiIO.ConfigFlags_ |= .DockingEnable;

	imGuiStyle := GetStyle();
	StyleColorsDark();
	
	imGuiStyle.FrameRounding = 3.0;
	imGuiStyle.GrabRounding = 3.0;

	ImGui_ImplGlfw_Init(app.Window, true);

	defer DestroyContext(imGuiContext);
	defer ImGui_ImplGlfw_Shutdown();

	objectShader: Shader;
	ShaderInit(*objectShader, "object.vert", "object.frag");

	CameraInit(*app.MainCamera, Vector3.{ 0.0, 0.0, 3.0 });

	vpBuffer := _CreateVPBuffer(0);
	vp := VP.{
		CameraGetViewMatrix(*app.MainCamera),
		CameraGetProjectionMatrix(*app.MainCamera, cast(float32) app.Width / cast(float32) app.Height)
	};

	lastX, lastY: float64;
	glfwGetCursorPos(app.Window, *lastX, *lastY);
	app.LastX = cast(float32) lastX;
	app.LastY = cast(float32) lastY;

	// sun
	sunColor := Vector3.{ 1.0, 0.96, 0.88 };
	dirLight := MakeDirLight(Vector3.{ -0.3, -0.5, -1.0 }, sunColor);
	dirLight.Ambient = sunColor * 0.3;
	dirLight.Diffuse = sunColor;
	dirLight.Specular = sunColor;

	defaultMaterial := Material.{ Vector3.{ 0.8, 0.8, 0.8 }, Vector3.{ 0.8, 0.8, 0.8 },
		Vector3.{ 0.2, 0.2, 0.2 }, 32.0 };

	now := glfwGetTime();
	last := glfwGetTime();
	deltaTime: float32 = 0.0;
	fps: u32 = 0;
	
	entity: Entity;
	EntityInit(*entity, "Player");

	AddComponent(*app.ECS, entity.ID, Transform);
	AddComponent(*app.ECS, entity.ID, Model);

	entityTransform := GetComponent(*app.ECS, entity.ID, Transform);
	entityTransform.* = Transform.{ Vector3.{0.0, 0.0, 0.0}, Vector3.{0.0, 0.0, 0.0}, Vector3.{1.0, 1.0, 1.0}};

	entityModel := GetComponent(*app.ECS, entity.ID, Model);
	ModelInit(entityModel, "gangster.fbx");

	glClearColor(0.0, 0.0, 0.0, 1.0);
	while !glfwWindowShouldClose(app.Window) 
	{
		now = glfwGetTime();
		deltaTime = cast(float32) (now - last);
		last = now;
		fps = cast(u32) (1 / deltaTime);

		//print("%\n", fps);
		
		// events
		glfwPollEvents();

		if glfwGetKey(app.Window, GLFW_KEY_W) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .FORWARD, deltaTime);
		if glfwGetKey(app.Window, GLFW_KEY_S) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .BACKWARD, deltaTime);
		if glfwGetKey(app.Window, GLFW_KEY_A) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .LEFT, deltaTime);
		if glfwGetKey(app.Window, GLFW_KEY_D) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .RIGHT, deltaTime);
		
		_UpdateCameraBuffers(*app, *vp, vpBuffer);

		// ui

		ImGui_ImplGlfw_NewFrame(app.Window);
		NewFrame();

		DockSpaceOverViewport(0, GetMainViewport(), .PassthruCentralNode);

		ShowDemoWindow();
	
		Render();

		// render
		glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_STENCIL_BUFFER_BIT);

		ShaderUse(*objectShader);
		ShaderSetMat4(*objectShader, "model", Matrix4_Identity);
		ShaderSetVec3(*objectShader, "viewPos", app.MainCamera.Position);
		ShaderSetDirLight(*objectShader, *dirLight);
		ShaderSetMaterial(*objectShader, *defaultMaterial);
		
		ShaderSetMat4(*objectShader, "model", GetModelMatrix(entityTransform));
		ModelDraw(entityModel, *objectShader);

		ImGui_ImplGlfw_RenderDrawLists(GetDrawData());
		glfwSwapBuffers(app.Window);

		reset_temporary_storage();
	}
}

_UpdateCameraBuffers :: (app: *App, vp: *VP, vpBuffer: u32)
{
	aspect: float32 = 1.0;
	if app.Height > 0
		aspect = cast(float32) app.Width / cast(float32) app.Height;

	vp.View = CameraGetViewMatrix(*app.MainCamera);
	vp.Projection = CameraGetProjectionMatrix(*app.MainCamera, aspect);

	_UpdateVPBuffer(vpBuffer, vp);
}

_CreateVPBuffer :: (binding: u32) -> u32
{
	buffer: u32 = 0;

	glGenBuffers(1, *buffer);
	glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
	glBufferData(GL_SHADER_STORAGE_BUFFER, size_of(VP), null, GL_DYNAMIC_DRAW);
	glBindBufferBase(GL_SHADER_STORAGE_BUFFER, binding, buffer);

	return buffer;
}

_UpdateVPBuffer :: (buffer: u32, vp: *VP)
{
	view := transpose(vp.View);
	projection := transpose(vp.Projection);

	transposedVP := VP.{
		view,
		projection
	};

	glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
	glBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, size_of(VP), *transposedVP);
}

_MouseButtonCallback :: (window: *GLFWwindow, button: s32, action: s32, mods: s32) #c_call
{
	io := GetIO();

	if io.WantCaptureMouse
		return;

	app := cast(*App) glfwGetWindowUserPointer(window);

	if button == GLFW_MOUSE_BUTTON_LEFT && action == GLFW_PRESS
	{
		if !app.CursorDisabled
		{
			glfwSetInputMode(window, GLFW_CURSOR, GLFW_CURSOR_DISABLED);
			app.CursorDisabled = true;
		}
	}
}

_KeyCallback :: (window: *GLFWwindow, key: s32, scancode: s32, action: s32, mods: s32) #c_call
{
	app := cast(*App) glfwGetWindowUserPointer(window);

	if key == GLFW_KEY_ESCAPE && action == GLFW_PRESS
	{
		if app.CursorDisabled
		{
			glfwSetInputMode(window, GLFW_CURSOR, GLFW_CURSOR_NORMAL);
			app.CursorDisabled = false;
		}
	}

	if key == GLFW_KEY_F1 && action == GLFW_PRESS
	{
		app.WireframeMode = !app.WireframeMode;

		if app.WireframeMode
			glPolygonMode(GL_FRONT_AND_BACK, GL_LINE);
		else
			glPolygonMode(GL_FRONT_AND_BACK, GL_FILL);
	}
}

_CursorPosCallback :: (window: *GLFWwindow, xOffset: float64, yOffset: float64) #c_call
{
	app := cast(*App) glfwGetWindowUserPointer(window);

	if (!app.CursorDisabled)
	{
		app.LastX = cast(float32) xOffset;
		app.LastY = cast(float32) yOffset;

		return;
	}
	
	push_context 
	{
		CameraProcessMouse(*app.MainCamera, cast(float32) (xOffset - app.LastX), cast(float32) (app.LastY - yOffset));
	}

	app.LastX = cast(float32) xOffset;
	app.LastY = cast(float32) yOffset;
}

_FramebufferCallback :: (window: *GLFWwindow, width: s32, height: s32) #c_call
{
	app := cast(*App) glfwGetWindowUserPointer(window);

	glViewport(0, 0, xx width, xx height);

	app.Width = xx width;
	app.Height = xx height;
}

App :: struct 
{
	Width: u32;
	Height: u32;
	Window: *GLFWwindow;
	MainCamera: Camera;
	ECS: EntityComponentSystem;
	LastX: float32;
	LastY: float32;
	WireframeMode: bool;
	CursorDisabled: bool;
}

VP :: struct
{
	View: Matrix4;
	Projection: Matrix4;
}

#load "ECS.jai";

#import, file "Mesh.jai";
#import, file "Shader.jai";
#import, file "Camera.jai";
#import, file "Assimp.jai";
#import, file "Light.jai";
#import, file "Texture.jai";
#import, file "Transform.jai";
#import, file "Model.jai";
#import, file "Entity.jai";

#import, file "../libs/glfw/module.jai";

#import "Basic";
#import "GL";
#import "Math";
#import "Random";

#load "imgui_glfw_gl.jai";
#import "ImGui";
