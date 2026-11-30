
main :: () {
	glfwInitResult := glfwInit();

	if !glfwInitResult 
		print("GLFW initialization failed!\n");
	
	defer glfwTerminate();
	
	random_seed(cast,trunc(u64) to_nanoseconds(current_time_monotonic()));

	app: App;
	AppInit(*app);
	defer glfwDestroyWindow(app.Window);

	glEnable(GL_DEPTH_TEST);
	glEnable(GL_STENCIL_TEST);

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

VP :: struct
{
	View: Matrix4;
	Projection: Matrix4;
}

#load "imgui_glfw_gl.jai";
#load "ECS.jai";
#load "App.jai";

#import, file "Mesh.jai";
#import, file "Shader.jai";
#import, file "Camera.jai";
#import, file "Assimp.jai";
#import, file "Light.jai";
#import, file "Texture.jai";
#import, file "Transform.jai";
#import, file "Model.jai";
#import, file "Entity.jai";

#import "Basic";
#import "GL";
#import "Math";
#import "Random";

#import "ImGui";
