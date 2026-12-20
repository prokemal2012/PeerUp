# PeerUp native iOS app

PeerUp combines peer tutoring with guided AI learning in a native SwiftUI app. Learners can build study paths, practice with Pip, find tutors, book sessions, and track their progress.

**Learn together, Rise together**

## Screenshots

<table>
  <tr>
    <td><img src="Screenshots/home.png" width="245" alt="Learning home"></td>
    <td><img src="Screenshots/course-path.png" width="245" alt="Learning roadmap"></td>
    <td><img src="Screenshots/lesson-math.png" width="245" alt="Typeset math lesson"></td>
  </tr>
  <tr>
    <td><img src="Screenshots/pip.png" width="245" alt="Pip tutoring"></td>
    <td><img src="Screenshots/tutors.png" width="245" alt="Tutor discovery"></td>
    <td><img src="Screenshots/profile.png" width="245" alt="Learner profile"></td>
  </tr>
</table>

All captures use fictional sample accounts. Additional screens are in [Screenshots](Screenshots/).

## Features

- Native email authentication with Clerk and guided profile onboarding
- AI learning paths, prepared lessons, recall cards, notes, and independently checked practice
- Native math notation, graph exploration, unit conversions, chemistry references, and listening tools
- Tutor applications, booking, direct messages, ratings, and lesson recaps
- Learning progress, achievements, and profile covers

The artwork is stored in the Xcode asset catalog. Pip’s static poses share one original illustration sheet.

## Learn by doing
Describe your topic, level, daily time and practice difficulty. AI plans six ordered lessons and saves the roadmap promptly. A lesson is prepared and independently checked when you enter it, then cached for future visits. Failed preparation leaves the saved roadmap intact. Existing full courses and completed progress remain readable. Finished sections can continue with further sections using the existing quota.

New lessons explain a concept, reveal a worked example one step at a time, offer a different practice problem with progressive hints, and address a common misconception. You can write your reasoning and opt into specific AI feedback. This feedback does not grant completion or certificate credit. The separate five-question practice includes application, error analysis, reasoning and transfer prompts, with shuffled options. Practice difficulty is selectable; all five answers must be correct to unlock the next lesson. Older practices retain their original question count.

## Educator screening
The native application has four steps: subjects, introduction, availability, and subject/teaching assessment. Each selected subject receives four or five independently checked questions. Applicants submit a short teaching demonstration. The server grades the multiple-choice answers; two independent AI reviews assess accuracy, clarity, scaffolding and learner support. A positive recommendation requires at least 80% in each subject and at least 3/4 on every rubric dimension. Ambiguous reviews recommend coordinator review; malformed or unavailable responses preserve the application for retry.

AI screening is a recommendation. A coordinator approves or declines platform tutoring access after inspecting the teaching example and AI report. It does not issue a professional teaching qualification. AI cannot grant the tutor role, and a coordinator decision supersedes a running AI review. Applicants see their feedback; hidden educator answer keys are excluded from normal responses and account exports. Name, age, email and photos from the profile are not sent to the AI reviewer.

## Run locally

1. Open `PeerUp.xcodeproj` in Xcode, resolve the Swift package dependencies, and choose a simulator. For an iPhone, select your own signing team.
2. Configure Clerk with `Configure Clerk.command` when using a separate Clerk instance. See [Clerk setup](Clerk-Setup.md).
3. Configure your own OpenRouter credential using `Configure AI.command`. Real credentials belong in the ignored `Backend/.env.local` file. The default model is `nvidia/nemotron-3.5-super-vl:free`.
4. Start the backend using `Start Backend.command`. For remote devices, configure a reachable HTTPS endpoint. See [Backend infrastructure](Backend-Infrastructure.md) and [Internet access](Internet-Access.md).
5. Run the app in Xcode with Command-R. The owner's existing app configuration targets the PeerUp development backend.

The backend uses SQLite by default and supports PostgreSQL. Account data, uploads, local environment settings, and deployment configuration are excluded from this repository.

## Development

The project includes native unit and UI tests. The backend suite can be run from the repository root using the verification dependencies.

```sh
python3 -m venv Backend/.venv
Backend/.venv/bin/python -m pip install -r Backend/requirements-verification.txt
Backend/.venv/bin/python -m unittest discover -s Backend -p 'test_*.py'
```

The current call transport supports nearby devices on the local network. GitHub hosts the source code and screenshots. The API runs separately.
