{
  # Matches Malix-Labs/Template docs/README.md
  defaultIssueTypes = [
    {
      name = "Bug";
      description = "Undesirable Behavior";
      color = "orange";
      is_enabled = true;
    }
    {
      name = "Feature";
      description = "New Functionality";
      color = "green";
      is_enabled = true;
    }
    {
      name = "Update";
      description = "";
      color = "yellow";
      is_enabled = true;
    }
    {
      name = "Enhancement";
      description = "Work on Existing Functionality";
      color = "blue";
      is_enabled = true;
    }
    {
      name = "Deprecation";
      description = "";
      color = "red";
      is_enabled = true;
    }
  ];

  defaultIssueFields = [
    {
      name = "Effort";
      data_type = "single_select";
      visibility = "all";
      options = [
        {
          name = "Extreme";
          color = "red";
          priority = 1;
        }
        {
          name = "Hard";
          color = "orange";
          priority = 2;
        }
        {
          name = "Medium";
          color = "yellow";
          priority = 3;
        }
        {
          name = "Easy";
          color = "blue";
          priority = 4;
        }
        {
          name = "Trivial";
          color = "green";
          priority = 5;
        }
      ];
    }
    {
      name = "Priority";
      data_type = "single_select";
      visibility = "all";
      options = [
        {
          name = "Urgent";
          color = "pink";
          priority = 1;
        }
        {
          name = "High";
          color = "red";
          priority = 2;
        }
        {
          name = "Medium";
          color = "yellow";
          priority = 3;
        }
        {
          name = "Low";
          color = "green";
          priority = 4;
        }
        {
          name = "Minor";
          color = "gray";
          priority = 5;
        }
      ];
    }
  ];
}
